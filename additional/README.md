# CampusBridge Report Metadata — eight additional REPORT DRAFTS

Created from the user's actual `CB Applications by Status` Report XML, plus the CampusBridge handbook's object/field names. All 8 report definitions were parsed as well-formed XML locally. **No Salesforce org dry-run, actual deployment, runtime query or dashboard verification was performed.** The live org's report field identifiers and reporting eligibility can differ from the object's field API names; validate before deploying.

## Files / scope

- `force-app/main/default/reports/CampusBridgeReports/`: eight individual `.report-meta.xml` drafts.
- `import-reports-safe.ps1`: safely copies them to the existing Salesforce project without replacing same-named local files.
- `check-report-fields.ps1`: checks the underlying custom object field API names via CLI in your connected org. This is a preflight, not a complete report metadata validator.
- `REPORT_INDEX.csv`: inventory and report-level limitations.
- **Does not include or overwrite** `CampusBridgeReports.reportFolder-meta.xml` (you already retrieved that, with existing sharing), or the existing `CB Applications by Status` report.

## Steps in PowerShell

Extract the ZIP into a separate folder (for example `D:\cbdeploy\CampusBridge_Reports_Batch`). Then:

```powershell
cd D:\cbdeploy\CampusBridge_Reports_Batch
.\check-report-fields.ps1 -OrgAlias campusbridge
.\import-reports-safe.ps1 -ProjectPath 'D:\cbdeploy\campusbridge-lwc'
cd D:\cbdeploy\campusbridge-lwc
```

Validate one report first:

```powershell
sf project deploy start -o campusbridge --dry-run -d force-app/main/default/reports/CampusBridgeReports/CB_Offers_by_Status.report-meta.xml
```

If Salesforce reports *Status: Succeeded*, deploy that exact file:

```powershell
sf project deploy start -o campusbridge -d force-app/main/default/reports/CampusBridgeReports/CB_Offers_by_Status.report-meta.xml
```

Inspect it in Salesforce Reports. Then repeat for the others with the same commands and their file names. Once each succeeds, you can deploy all remaining reports from `force-app/main/default/reports/CampusBridgeReports` together; note a failed component may block the batch.

**If a field identifier or report type fails validation**, do not deploy the affected draft. Instead, create one simple report of that object in Report Builder, retrieve its XML, and copy that org-generated field/reportType identifier into the draft. Underlying sObject `describe` alone does not guarantee valid report metadata identifiers.

## KPI integrity / naming

- `CB Enrollments by Intake` counts enrollments. It does **not** compare them with intake capacity; the latter needs a suitable intake report type or data source.
- `CB Unpaid Charges by Category` counts charges not in Paid/Voided status. It does **not** calculate the outstanding rupee balance. Do not claim that Gross_Amount__c is the unpaid balance.
- `CB Payments Awaiting Verification` filters to `Payment__c.Status__c = Draft` as described in the handbook. Confirm the exact picklist literal in your org.
- `CB Attendance by Status` is not the percentage of attendance per student / below-75% KPI.
- `CB Results by Grade` counts grade codes, not course-level pass rates; verify the actual `Grade__c` field on Result_Attempt__c.
- `CB Event Registrations by Status` counts status values; showing registrations per event requires the event lookup's actual field API name.
- The existing report `CB Applications by Status` is left untouched.

## Dashboard

Once the reports deploy successfully, add them as source reports under **Dashboards → CampusBridge Registrar Dashboard**. Dashboard metadata is **not included** in this package. Avoid using one of these proxy reports to imply a KPI it does not actually calculate.

## Data access

The Report Folder XML you shared grants Manage access only to your administrator. It was deliberately **not** changed. Share the report folder (and later the dashboard folder) with authorized registrar/staff as appropriate. Check the running user's field/object/report permissions. Financial and applicant data should not be accessible to unauthorized portal accounts.
