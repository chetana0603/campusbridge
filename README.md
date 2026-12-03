# CampusBridge

A Salesforce platform that takes a university applicant from first application to published exam results, on one data model and one login.

An applicant applies, receives an offer, accepts it and pays through an Experience Cloud portal. Finance verifies the payment, and the system enrols them automatically and switches their portal access from applicant to student. From there the student sees courses, attendance, fees, events and published results. Staff personas (Admissions, Registrar, Finance, Exams, Events, Dean, HOD, Faculty) each get their own app, permissions and dashboards.

## Demo stories

**Story 1: new applicant, end to end.** Apply on the portal, Admissions allocates seats, the applicant accepts the offer and pays, Finance verifies the payment, enrolment completes (student number, Program Enrollment, status moves to Enrolled) and the portal role switches to student.

**Story 2: existing student.** My Studies (course registrations per semester, results shown only once published, otherwise "Pending"), event registration, and the student summary.

## Architecture

```
Experience Cloud portal ──► LWC ──► @AuraEnabled Apex ──► Service classes ──► Custom objects
                                                  ▲
Screen flows / quick actions ──► Invocable actions┘
Scheduled and batch Apex: offer expiry, notifications, case SLA, event hold sweep, allocation, roster
```

Logic lives in service classes (`AdmissionService`, `EnrollmentService`, `RosterService`, `SemesterService`, `ExamService`, `ResultService`, `FinanceService`, `EventService`, `TransferService`, `AttendanceService`, `ScholarshipService`, `ScreeningService`, `PortalService` and others). Flows and LWCs call thin action or controller classes, which call the services. Declarative tools are used where they are enough, and Apex where they are not.

### Data model

One Contact is the person throughout, first as applicant and then as student.

```
Contact → Program → Curriculum Version → Program Intake → Admission Pool
        → Application → Admission Offer → Program Enrollment
        → Semester Enrollment → Course Registration → Exam Registration → Result Attempt
```

- **Program Enrollment is the hinge.** Before it exists someone is an applicant, and once it exists they are a student. The portal role switch (`PortalRoleGrant`) is triggered by its creation.
- **Curriculum Version is separate from Program**, so a cohort can finish on an older syllabus while a new one starts on the new edition.
- **Admission Pool is separate from Program Intake.** The intake is the cohort, and pools are quotas inside it, which is why seat allocation runs per pool.
- **Result Attempt keeps full history.** `Course Registration.Current_Result__c` points at the winning attempt, and `Supersedes__c` links a re-sit to the one it replaces.
- All lookups use `deleteConstraint = Restrict`, which gives referential integrity without cascade delete or forced sharing inheritance.
- Elective Option, Elective Preference and Timetable Slot are empty placeholder objects. Electives and timetabling were scoped out.

### Security

- Eleven persona permission sets, plus `CB_Person_Details` and `CB_Portal_Extras` (RunFlow and portal object/class access).
- Custom permissions: CB Bypass Event Status, CB Record Offer Response, CB Run Allocation, CB Review Application.
- Profiles stay minimal. Everything is granted through permission sets.
- Portal-facing logic that needs to read or write across records runs in `without sharing` classes (`PortalOfferAccept`, `PortalDraftRemover`, `PortalRoleGrant`, `PortalOfferAction.readOffer`), each doing one narrow job.
- `gen_permsets.js` in `additional/` generates the permission sets. Some later changes were made in the UI and are not in the generator, so do not regenerate all sets blindly.

### Components

| Area | What |
| --- | --- |
| Portal | `cbPortalHome`, `cbApplicantPortal`, `cbAdmissionsWorkspace`, `studentCoursesResults` (My Studies), `studentSummaryCard`, `studentTerm` |
| Flows | Event register/cancel/approval/sweep, transfer request/decide, scholarship run, roster finalize, teacher assign, payment verify, exam withdraw, slot attendance, application submit/review |
| Batch and scheduled | Offer expiry (hourly), case SLA, event hold sweep, allocation, roster, semester start |
| Reports and dashboards | One dashboard per persona, backed by the `CampusBridgeReports` folder |

## Repository layout

```
force-app/main/default/   Metadata: objects, classes, triggers, flows, LWC, permission sets, reports, dashboards
seed/                     Anonymous Apex for demo data and access fixes
additional/               Generators, helper scripts and manifests
docs/                     Status notes, flows runbook, test results
```

## Deploy

Prerequisites: Salesforce CLI, a sandbox or Developer Edition org, and Experience Cloud enabled.

```bash
sf org login web --alias campusbridge
sf project deploy start --target-org campusbridge --source-dir force-app
```

If the deploy is blocked by scheduled jobs, enable **Allow deployments with Apex jobs pending** in Setup → Deployment Settings.

Seed demo data by running the scripts in `seed/` in numeric order:

```bash
sf apex run --target-org campusbridge --file seed/seed1_students.apex
```

`user1_check_and_contact.apex`, `user2_create_user.apex` and `user3_set_password.apex` create an extra demo applicant. They contain a throwaway demo password, so change it and keep this repo private if the org is ever used for anything real.

## Testing

```bash
sf apex run test --target-org campusbridge --test-level RunLocalTests --code-coverage --result-format human --wait 20
```

`AcceptanceJourneyTest` covers the whole admission-to-enrolment chain end to end. Each service has its own test class (for example `RosterServiceTest`, `ResultServiceTest`, `FinanceServiceTest`, `EventServiceTest`).

Latest run (3 December 2026, `RunLocalTests`): **182 tests, all passing, 0% failing, 68% org-wide Apex coverage.** The full report is in [`docs/test-results.txt`](docs/test-results.txt).

Org-wide coverage is below the 75% Salesforce requires for a production deployment. That limit does not apply to sandboxes or Developer Edition orgs, but it would need raising before a production release. An earlier run showed three failures; those were throwaway diagnostic classes used while debugging portal permissions, and they have been removed.

The deploy command above was checked with a dry run against the development org and validates all 1,199 components.

## Lessons learned

- Fields deployed as metadata have no access until a permission set grants them.
- In this org, Apex behaved as if object and field permissions and sharing applied to portal users. The fix is either to grant access, or to move the logic into a new `without sharing` class.
- Several misleading errors ("List has no rows", "No such column", "sObject type not supported", `tmpVar1`) were all missing permissions underneath.
- Permission set assignment is mixed DML, so it has to run in a Queueable.
- Emails are queued as `Notification_Work__c` records and sent by a scheduled job rather than instantly.
- Declined offers do not re-allocate the seat automatically. Admissions runs Allocate Seats again.

## Known limitations

- Portal licences: Customer Community Plus is a small fixed pool, so only a handful of portal users can exist at once.
- Cancel Event, Transfer, Withdraw Exam and Book Exam are back-end flows without portal pages yet, and Book Exam still needs activating.
- The role-based portal menu and a "reason shown" message on Needs Correction and Rejected applications are polish items still open.
