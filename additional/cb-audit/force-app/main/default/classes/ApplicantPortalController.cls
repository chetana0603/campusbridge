public with sharing class ApplicantPortalController {

    @TestVisible
    private static Id testContactId;

    private static Id currentContactId() {
        if (Test.isRunningTest() && testContactId != null) {
            return testContactId;
        }

        User u = [
            SELECT ContactId, IsPortalEnabled
            FROM User
            WHERE Id = :UserInfo.getUserId()
            LIMIT 1
        ];

        if (!u.IsPortalEnabled || u.ContactId == null) {
            throw new AuraHandledException(
                'Please sign in to your CampusBridge applicant account.'
            );
        }

        return u.ContactId;
    }


    @AuraEnabled(cacheable=true)
    public static CBApplicantProfileDTO getMyProfile() {
        Id cid = currentContactId();

        Contact c = [
            SELECT FirstName, LastName, Email, Birthdate, Phone,
                   Gender__c, Nationality__c,
                   Guardian_Name__c, Guardian_Phone__c
            FROM Contact
            WHERE Id = :cid
            LIMIT 1
        ];

        CBApplicantProfileDTO p = new CBApplicantProfileDTO();
        p.firstName = c.FirstName;
        p.lastName = c.LastName;
        p.email = c.Email;
        p.birthdate = c.Birthdate;
        p.phone = c.Phone;
        p.gender = c.Gender__c;
        p.nationality = c.Nationality__c;
        p.guardianName = c.Guardian_Name__c;
        p.guardianPhone = c.Guardian_Phone__c;
        return p;
    }


    @AuraEnabled(cacheable=true)
    public static List<CBAdmissionPoolOptionDTO> getOpenPools() {
        currentContactId();

        Datetime nowTime = System.now();
        List<CBAdmissionPoolOptionDTO> result = new List<CBAdmissionPoolOptionDTO>();

        for (Admission_Pool__c p : [
            SELECT Id, Name, Route_Code__c,
                   Minimum_Eligible__c, Maximum_Eligible__c,
                   Program_Intake__c,
                   Program_Intake__r.Name,
                   Program_Intake__r.Applications_Close__c,
                   Program_Intake__r.Curriculum__r.Program__r.Name
            FROM Admission_Pool__c
            WHERE Program_Intake__r.Status__c = 'Open'
              AND Program_Intake__r.Applications_Open__c <= :nowTime
              AND Program_Intake__r.Applications_Close__c > :nowTime
              AND Capacity__c > 0
            ORDER BY Program_Intake__r.Name, Route_Code__c
            LIMIT 100
        ]) {
            CBAdmissionPoolOptionDTO option = new CBAdmissionPoolOptionDTO();
            option.poolId = p.Id;
            option.intakeId = p.Program_Intake__c;
            option.programName =
                p.Program_Intake__r.Curriculum__r.Program__r.Name;
            option.intakeName = p.Program_Intake__r.Name;
            option.routeName = p.Name;
            option.routeCode = p.Route_Code__c;
            option.minimumScore = p.Minimum_Eligible__c;
            option.maximumScore = p.Maximum_Eligible__c;
            option.deadline =
                p.Program_Intake__r.Applications_Close__c;

            result.add(option);
        }

        return result;
    }


    @AuraEnabled(cacheable=true)
    public static List<CBApplicantApplicationSummaryDTO> getMyApplications() {
        Id cid = currentContactId();

        List<Application__c> apps = [
            SELECT Id, Name, Status__c, Reason__c,
                   Submitted_At__c, Correction_Due_At__c,
                   Evidence_Verified__c,
                   Pool__r.Program_Intake__r.Name
            FROM Application__c
            WHERE Applicant__c = :cid
            ORDER BY CreatedDate DESC
            LIMIT 100
        ];

        Set<Id> appIds = new Set<Id>();
        for (Application__c a : apps) {
            appIds.add(a.Id);
        }

        Map<Id, Admission_Offer__c> offers =
            new Map<Id, Admission_Offer__c>();

        if (!appIds.isEmpty()) {
            for (Admission_Offer__c o : [
                SELECT Id, Application__c, Status__c,
                       Accept_By__c, Issued_At__c
                FROM Admission_Offer__c
                WHERE Application__c IN :appIds
                ORDER BY Issued_At__c ASC
            ]) {
                offers.put(o.Application__c, o);
            }
        }

        List<CBApplicantApplicationSummaryDTO> result =
            new List<CBApplicantApplicationSummaryDTO>();

        for (Application__c a : apps) {
            CBApplicantApplicationSummaryDTO item = new CBApplicantApplicationSummaryDTO();
            item.applicationId = a.Id;
            item.applicationNumber = a.Name;
            item.programName = a.Pool__r.Program_Intake__r.Name;
            item.status = a.Status__c;
            item.correctionReason = a.Reason__c;
            item.correctionDeadline = a.Correction_Due_At__c;
            item.submittedAt = a.Submitted_At__c;
            item.evidenceVerified = a.Evidence_Verified__c;

            item.canEdit =
                a.Status__c == 'Draft'
                || (
                    a.Status__c == 'Submitted'
                    && a.Evidence_Verified__c != true
                )
                || (
                    a.Status__c == 'Needs Correction'
                    && (
                        a.Correction_Due_At__c == null
                        || a.Correction_Due_At__c >= System.now()
                    )
                );

            Admission_Offer__c o = offers.get(a.Id);
            if (o != null) {
                item.offerId = o.Id;
                item.offerStatus = o.Status__c;
                item.offerDeadline = o.Accept_By__c;
            }

            result.add(item);
        }

        return result;
    }

    // ---------- Applicant form and lifecycle ----------

    private static Application__c ownedApplication(Id appId, Id contactId) {
        List<Application__c> rows = [
            SELECT Id, Applicant__c, Pool__c, Status__c,
                   Evidence_Verified__c, Submitted_At__c,
                   Correction_Due_At__c
            FROM Application__c
            WHERE Id = :appId AND Applicant__c = :contactId
            LIMIT 1 FOR UPDATE
        ];
        if (rows.isEmpty()) {
            throw new AuraHandledException('Application not found or access denied.');
        }
        return rows[0];
    }

    private static void checkEditable(Application__c a) {
        Boolean allowed =
            a.Status__c == 'Draft' ||
            (a.Status__c == 'Submitted' && a.Evidence_Verified__c != true) ||
            (a.Status__c == 'Needs Correction' &&
                (a.Correction_Due_At__c == null ||
                 a.Correction_Due_At__c >= System.now()));

        if (!allowed) {
            throw new AuraHandledException(
                'This application is locked and cannot be edited.'
            );
        }
    }

    private static Admission_Pool__c poolFor(Id poolId) {
        List<Admission_Pool__c> rows = [
            SELECT Id, Program_Intake__c,
                   Program_Intake__r.Status__c,
                   Program_Intake__r.Applications_Open__c,
                   Program_Intake__r.Applications_Close__c
            FROM Admission_Pool__c
            WHERE Id = :poolId LIMIT 1
        ];
        if (rows.isEmpty()) {
            throw new AuraHandledException('Invalid admission program.');
        }
        return rows[0];
    }

    private static void checkOpen(Admission_Pool__c p) {
        Datetime nowTime = System.now();
        if (p.Program_Intake__r.Status__c != 'Open' ||
            p.Program_Intake__r.Applications_Open__c == null ||
            p.Program_Intake__r.Applications_Close__c == null ||
            p.Program_Intake__r.Applications_Open__c > nowTime ||
            p.Program_Intake__r.Applications_Close__c < nowTime) {
            throw new AuraHandledException(
                'This admission intake is not currently accepting applications.'
            );
        }
    }

    @AuraEnabled(cacheable=true)
    public static CBApplicantFormDTO getApplicationForm(Id applicationId) {
        Id cid = currentContactId();

        Contact c = [
            SELECT FirstName, LastName, Email, Birthdate, Phone,
                   Gender__c, Nationality__c,
                   Guardian_Name__c, Guardian_Phone__c
            FROM Contact WHERE Id = :cid LIMIT 1
        ];

        CBApplicantFormDTO f = new CBApplicantFormDTO();
        f.firstName = c.FirstName;
        f.lastName = c.LastName;
        f.email = c.Email;
        f.birthdate = c.Birthdate;
        f.phone = c.Phone;
        f.gender = c.Gender__c;
        f.nationality = c.Nationality__c;
        f.guardianName = c.Guardian_Name__c;
        f.guardianPhone = c.Guardian_Phone__c;

        if (applicationId == null) {
            return f;
        }

        List<Application__c> rows = [
            SELECT Id, Pool__c, Status__c, Merit_Value__c,
                   Previous_Institution__c, Board_or_University__c,
                   Qualifying_Exam__c, Passing_Year__c,
                   Category__c, Statement__c, Reason__c,
                   Submitted_At__c, Correction_Due_At__c
            FROM Application__c
            WHERE Id = :applicationId AND Applicant__c = :cid
            LIMIT 1
        ];

        if (rows.isEmpty()) {
            throw new AuraHandledException('Application not found or access denied.');
        }

        Application__c a = rows[0];
        f.applicationId = a.Id;
        f.poolId = a.Pool__c;
        f.status = a.Status__c;
        f.merit = a.Merit_Value__c;
        f.previousInstitution = a.Previous_Institution__c;
        f.board = a.Board_or_University__c;
        f.qualifyingExam = a.Qualifying_Exam__c;
        f.passingYear = a.Passing_Year__c == null
            ? null : a.Passing_Year__c.intValue();
        f.category = a.Category__c;
        f.statement = a.Statement__c;
        f.submittedAt = a.Submitted_At__c;
        f.correctionReason = a.Reason__c;
        f.correctionDeadline = a.Correction_Due_At__c;
        return f;
    }

    @AuraEnabled
    public static Id saveApplication(CBApplicantFormDTO form) {
        Id cid = currentContactId();

        if (form == null) {
            throw new AuraHandledException('Application data is required.');
        }
        if (form.merit != null && form.merit < 0) {
            throw new AuraHandledException('Score cannot be negative.');
        }

        Application__c a;

        if (form.applicationId != null) {
            a = ownedApplication(form.applicationId, cid);
            checkEditable(a);

            if (form.poolId != null && form.poolId != a.Pool__c) {
                throw new AuraHandledException(
                    'An existing application cannot be moved to a different route.'
                );
            }
        } else {
            if (form.poolId == null) {
                throw new AuraHandledException('Choose an admission program.');
            }

            Admission_Pool__c p = poolFor(form.poolId);
            checkOpen(p);

            String key = String.valueOf(cid) + '-' +
                         String.valueOf(p.Program_Intake__c);

            List<Application__c> existing = [
                SELECT Id, Applicant__c, Pool__c, Status__c,
                       Evidence_Verified__c, Submitted_At__c,
                       Correction_Due_At__c
                FROM Application__c
                WHERE Application_Key__c = :key
                LIMIT 1 FOR UPDATE
            ];

            if (!existing.isEmpty()) {
                a = existing[0];
                if (a.Applicant__c != cid) {
                    throw new AuraHandledException('Access denied.');
                }
                checkEditable(a);
                if (a.Pool__c != form.poolId) {
                    throw new AuraHandledException(
                        'You already have an application for this intake.'
                    );
                }
            } else {
                a = new Application__c(
                    Applicant__c = cid,
                    Pool__c = p.Id,
                    Application_Key__c = key,
                    Status__c = 'Draft',
                    Stage_Entered_At__c = System.now()
                );
            }
        }

        // Drafts may be incomplete, but submitted applications may not.
        if (a.Status__c == 'Submitted') {
            requireCompleteSubmittedForm(form, cid);
        }

        // Update only approved Contact fields. Email/login changes
        // require a separate identity-verification workflow.
        Contact c = new Contact(Id = cid);
        if (form.firstName != null) {
            c.FirstName = form.firstName.trim();
        }
        if (!String.isBlank(form.lastName)) {
            c.LastName = form.lastName.trim();
        }
        c.Birthdate = form.birthdate;
        c.Phone = form.phone;
        c.Gender__c = String.isBlank(form.gender) ? null : form.gender;
        c.Nationality__c = form.nationality;
        c.Guardian_Name__c = form.guardianName;
        c.Guardian_Phone__c = form.guardianPhone;
        update c;

        a.Merit_Value__c = form.merit;
        a.Previous_Institution__c = form.previousInstitution;
        a.Board_or_University__c = form.board;
        a.Qualifying_Exam__c = form.qualifyingExam;
        a.Passing_Year__c = form.passingYear;
        a.Category__c = String.isBlank(form.category)
            ? null : form.category;
        a.Statement__c = form.statement;

        // Never accept Status, Applicant, verification or submitted
        // timestamp values from the browser.
        if (a.Id == null) {
            try {
                insert a;
            } catch (DmlException e) {
                throw new AuraHandledException(
                    'Could not save this draft. Check whether an application already exists for this intake.'
                );
            }
        } else {
            update a;
        }

        return a.Id;
    }


    // A submitted application must remain complete after every edit.
    private static void requireCompleteSubmittedForm(
        CBApplicantFormDTO f, Id cid
    ) {
        Contact identity = [
            SELECT Email FROM Contact WHERE Id = :cid LIMIT 1
        ];

        List<String> missing = new List<String>();

        if (String.isBlank(f.firstName)) missing.add('first name');
        if (String.isBlank(f.lastName)) missing.add('last name');
        if (String.isBlank(identity.Email)) missing.add('email');
        if (f.birthdate == null) missing.add('date of birth');
        if (String.isBlank(f.phone)) missing.add('phone');
        if (String.isBlank(f.guardianName)) missing.add('guardian name');
        if (String.isBlank(f.guardianPhone)) missing.add('guardian phone');
        if (String.isBlank(f.previousInstitution)) missing.add('previous institution');
        if (String.isBlank(f.board)) missing.add('board or university');
        if (String.isBlank(f.qualifyingExam)) missing.add('qualifying exam');
        if (f.passingYear == null) missing.add('passing year');
        if (String.isBlank(f.category)) missing.add('admission category');
        if (f.merit == null) missing.add('score');

        if (!missing.isEmpty()) {
            throw new AuraHandledException(
                'A submitted application must remain complete. Missing: ' +
                String.join(missing, ', ')
            );
        }

        if (f.birthdate > Date.today().addYears(-14)) {
            throw new AuraHandledException(
                'Please check your date of birth.'
            );
        }
    }

    private static void requireComplete(Id contactId, Id appId) {
        Contact c = [
            SELECT FirstName, LastName, Email, Birthdate, Phone,
                   Guardian_Name__c, Guardian_Phone__c
            FROM Contact WHERE Id = :contactId LIMIT 1
        ];

        Application__c a = [
            SELECT Merit_Value__c, Previous_Institution__c,
                   Board_or_University__c, Qualifying_Exam__c,
                   Passing_Year__c, Category__c
            FROM Application__c WHERE Id = :appId LIMIT 1
        ];

        List<String> missing = new List<String>();
        if (String.isBlank(c.FirstName)) missing.add('first name');
        if (String.isBlank(c.LastName)) missing.add('last name');
        if (String.isBlank(c.Email)) missing.add('email');
        if (c.Birthdate == null) missing.add('date of birth');
        if (String.isBlank(c.Phone)) missing.add('phone');
        if (String.isBlank(c.Guardian_Name__c)) missing.add('guardian name');
        if (String.isBlank(c.Guardian_Phone__c)) missing.add('guardian phone');
        if (String.isBlank(a.Previous_Institution__c)) missing.add('previous institution');
        if (String.isBlank(a.Board_or_University__c)) missing.add('board or university');
        if (String.isBlank(a.Qualifying_Exam__c)) missing.add('qualifying exam');
        if (a.Passing_Year__c == null) missing.add('passing year');
        if (String.isBlank(a.Category__c)) missing.add('admission category');
        if (a.Merit_Value__c == null) missing.add('score');

        if (!missing.isEmpty()) {
            throw new AuraHandledException(
                'Complete these fields: ' + String.join(missing, ', ')
            );
        }
        if (c.Birthdate > Date.today().addYears(-14)) {
            throw new AuraHandledException('Please check your date of birth.');
        }
    }

    @AuraEnabled
    public static String submitApplication(Id applicationId) {
        Id cid = currentContactId();
        Application__c a = ownedApplication(applicationId, cid);
        checkEditable(a);

        if (a.Status__c != 'Draft' && a.Status__c != 'Submitted') {
            throw new AuraHandledException(
                'Use Resubmit for an application returned for correction.'
            );
        }

        // First submission must still be within the intake window.
        if (a.Status__c == 'Draft') {
            checkOpen(poolFor(a.Pool__c));
        }

        requireComplete(cid, a.Id);

        Datetime nowTime = System.now();
        if (a.Submitted_At__c == null) {
            a.Submitted_At__c = nowTime;
        }
        if (a.Status__c != 'Submitted') {
            a.Stage_Entered_At__c = nowTime;
        }
        a.Status__c = 'Submitted';
        update a;

        return 'Application submitted successfully.';
    }

    @AuraEnabled
    public static String resubmitApplication(Id applicationId) {
        Id cid = currentContactId();
        Application__c a = ownedApplication(applicationId, cid);

        if (a.Status__c != 'Needs Correction') {
            throw new AuraHandledException(
                'Only applications needing correction can be resubmitted.'
            );
        }
        checkEditable(a);

        Admission_Pool__c p = poolFor(a.Pool__c);
        if (p.Program_Intake__r.Status__c == 'Enrollment Closed') {
            throw new AuraHandledException(
                'This intake has completed enrollment.'
            );
        }

        requireComplete(cid, a.Id);
        Datetime nowTime = System.now();

        a.Status__c = 'Submitted';
        a.Reason__c = null;
        a.Evidence_Verified__c = false;
        a.Evidence_Verified_At__c = null;
        a.Evidence_Verified_By__c = null;
        a.Last_Resubmitted_At__c = nowTime;
        a.Stage_Entered_At__c = nowTime;

        // Original Submitted_At__c is deliberately untouched.
        update a;
        return 'Corrections resubmitted for Admissions verification.';
    }

    @AuraEnabled
    public static String withdrawApplication(Id applicationId) {
        Id cid = currentContactId();
        Application__c a = ownedApplication(applicationId, cid);

        Set<String> allowed = new Set<String>{
            'Draft', 'Submitted', 'Needs Correction',
            'Eligible', 'Waitlisted'
        };

        if (!allowed.contains(a.Status__c)) {
            throw new AuraHandledException(
                'This application cannot be withdrawn at its current stage.'
            );
        }

        Integer openOffers = [
            SELECT COUNT() FROM Admission_Offer__c
            WHERE Application__c = :a.Id
              AND Status__c IN ('Issued', 'Accepted')
        ];
        if (openOffers > 0) {
            throw new AuraHandledException(
                'An active offer must be handled through the offer response process.'
            );
        }

        Datetime nowTime = System.now();
        a.Status__c = 'Withdrawn';
        a.Withdrawn_At__c = nowTime;
        a.Stage_Entered_At__c = nowTime;
        update a;

        return 'Application withdrawn.';
    }

}