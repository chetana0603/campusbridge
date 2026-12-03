@IsTest
private class ApplicantPortalControllerTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(
            Name = 'Portal Test Campus',
            Code__c = 'APTC',
            Active__c = true
        );
        insert campus;

        Department__c dept = new Department__c(
            Name = 'Portal Test Department',
            Code__c = 'APTD',
            Active__c = true
        );
        insert dept;

        Program__c program = new Program__c(
            Name = 'Portal Test Program',
            Code__c = 'APTP',
            Department__c = dept.Id,
            Level__c = 'UG',
            Duration_Semester__c = 8,
            Active__c = true
        );
        insert program;

        Curriculum_Version__c curriculum =
            new Curriculum_Version__c(
                Name = 'Portal Test Curriculum',
                Program__c = program.Id,
                Version_Code__c = 'V1',
                Version_Key__c = 'APTP|V1',
                Status__c = 'Published',
                Academic_Policy_Code__c = 'UG_Default_2026'
            );
        insert curriculum;

        Datetime nowTime = System.now();

        Program_Intake__c openIntake =
            new Program_Intake__c(
                Name = 'Portal Open Intake',
                Curriculum__c = curriculum.Id,
                Campus__c = campus.Id,
                Entry_Year__c = 2027,
                Intake_Code__c = 'AP-OPEN-2027',
                Capacity__c = 10,
                Status__c = 'Open',
                Applications_Open__c = nowTime.addDays(-1),
                Applications_Close__c = nowTime.addDays(7)
            );

        Program_Intake__c closedIntake =
            new Program_Intake__c(
                Name = 'Portal Closed Intake',
                Curriculum__c = curriculum.Id,
                Campus__c = campus.Id,
                Entry_Year__c = 2026,
                Intake_Code__c = 'AP-CLOSED-2026',
                Capacity__c = 10,
                Status__c = 'Enrollment Closed',
                Applications_Open__c = nowTime.addDays(-1),
                Applications_Close__c = nowTime.addDays(7)
            );

        insert new List<Program_Intake__c>{
            openIntake, closedIntake
        };

        Admission_Pool__c openPool =
            new Admission_Pool__c(
                Program_Intake__c = openIntake.Id,
                Route_Code__c = 'GEN',
                Pool_Key__c = 'AP-OPEN-POOL',
                Capacity__c = 5,
                Minimum_Eligible__c = 40,
                Maximum_Eligible__c = 100,
                Ranking_Direction__c = 'Higher First'
            );

        Admission_Pool__c closedPool =
            new Admission_Pool__c(
                Program_Intake__c = closedIntake.Id,
                Route_Code__c = 'GEN',
                Pool_Key__c = 'AP-CLOSED-POOL',
                Capacity__c = 5,
                Ranking_Direction__c = 'Higher First'
            );

        insert new List<Admission_Pool__c>{
            openPool, closedPool
        };

        Contact mine = new Contact(
            FirstName = 'Ada',
            LastName = 'ApplicantPortalMine',
            Email = 'ada-portal@example.com',
            Phone = '9999999999',
            Birthdate = Date.today().addYears(-18),
            Guardian_Name__c = 'Test Guardian',
            Guardian_Phone__c = '8888888888'
        );

        Contact other = new Contact(
            FirstName = 'Other',
            LastName = 'ApplicantPortalOther',
            Email = 'other-portal@example.com'
        );

        insert new List<Contact>{ mine, other };

        Application__c draft = new Application__c(
            Applicant__c = mine.Id,
            Pool__c = openPool.Id,
            Application_Key__c = mine.Id + '-' + openIntake.Id,
            Status__c = 'Draft'
        );

        Application__c offered = new Application__c(
            Applicant__c = mine.Id,
            Pool__c = closedPool.Id,
            Application_Key__c = mine.Id + '-' + closedIntake.Id,
            Status__c = 'Offered',
            Merit_Value__c = 90,
            Evidence_Verified__c = true,
            Submitted_At__c = nowTime.addDays(-10)
        );

        Application__c someoneElses = new Application__c(
            Applicant__c = other.Id,
            Pool__c = openPool.Id,
            Application_Key__c = other.Id + '-' + openIntake.Id,
            Status__c = 'Submitted',
            Merit_Value__c = 85,
            Submitted_At__c = nowTime
        );

        insert new List<Application__c>{
            draft, offered, someoneElses
        };

        insert new Admission_Offer__c(
            Application__c = offered.Id,
            Status__c = 'Issued',
            Issued_At__c = nowTime,
            Accept_By__c = nowTime.addDays(5)
        );
    }

    private static Id myContact() {
        return [
            SELECT Id
            FROM Contact
            WHERE LastName = 'ApplicantPortalMine'
            LIMIT 1
        ].Id;
    }

    @IsTest
    static void applicantCanReadOwnProfile() {
        ApplicantPortalController.testContactId = myContact();

        Test.startTest();
        CBApplicantProfileDTO profile =
            ApplicantPortalController.getMyProfile();
        Test.stopTest();

        System.assertEquals('Ada', profile.firstName);
        System.assertEquals(
            'ApplicantPortalMine',
            profile.lastName
        );
        System.assertEquals(
            'ada-portal@example.com',
            profile.email
        );
        System.assertEquals(
            'Test Guardian',
            profile.guardianName
        );
    }

    @IsTest
    static void closedIntakesAreNotDisplayed() {
        ApplicantPortalController.testContactId = myContact();

        Test.startTest();
        List<CBAdmissionPoolOptionDTO> pools =
            ApplicantPortalController.getOpenPools();
        Test.stopTest();

        System.assertEquals(
            1,
            pools.size(),
            'Only the open admission pool should appear'
        );

        System.assertEquals(
            'Portal Open Intake',
            pools[0].intakeName
        );

        System.assertEquals(
            'Portal Test Program',
            pools[0].programName
        );
    }

    @IsTest
    static void applicantOnlySeesOwnApplicationsAndOffers() {
        ApplicantPortalController.testContactId = myContact();

        Test.startTest();
        List<CBApplicantApplicationSummaryDTO> apps =
            ApplicantPortalController.getMyApplications();
        Test.stopTest();

        System.assertEquals(
            2,
            apps.size(),
            'The other applicant must not appear'
        );

        Map<String, CBApplicantApplicationSummaryDTO>
            byStatus =
            new Map<String, CBApplicantApplicationSummaryDTO>();

        for (CBApplicantApplicationSummaryDTO app : apps) {
            byStatus.put(app.status, app);
        }

        System.assert(
            byStatus.containsKey('Draft'),
            'Own draft should be visible'
        );
        System.assert(
            byStatus.containsKey('Offered'),
            'Own offer should be visible'
        );

        System.assertEquals(true, byStatus.get('Draft').canEdit);
        System.assertEquals(false, byStatus.get('Offered').canEdit);

        System.assertNotEquals(
            null,
            byStatus.get('Offered').offerId
        );
        System.assertEquals(
            'Issued',
            byStatus.get('Offered').offerStatus
        );
    }

    @IsTest
    static void correctionDeadlineControlsEditIndicator() {
        ApplicantPortalController.testContactId = myContact();

        Application__c draft = [
            SELECT Id
            FROM Application__c
            WHERE Applicant__c = :myContact()
            AND Status__c = 'Draft'
            LIMIT 1
        ];

        update new Application__c(
            Id = draft.Id,
            Status__c = 'Needs Correction',
            Reason__c = 'Please replace your transcript.',
            Correction_Due_At__c = System.now().addDays(2)
        );

        List<CBApplicantApplicationSummaryDTO> apps =
            ApplicantPortalController.getMyApplications();

        for (CBApplicantApplicationSummaryDTO app : apps) {
            if (app.status == 'Needs Correction') {
                System.assertEquals(true, app.canEdit);
                System.assertEquals(
                    'Please replace your transcript.',
                    app.correctionReason
                );
            }
        }

        update new Application__c(
            Id = draft.Id,
            Correction_Due_At__c = System.now().addDays(-1)
        );

        apps = ApplicantPortalController.getMyApplications();

        Boolean checkedExpired = false;

        for (CBApplicantApplicationSummaryDTO app : apps) {
            if (app.status == 'Needs Correction') {
                System.assertEquals(false, app.canEdit);
                checkedExpired = true;
            }
        }

        System.assert(checkedExpired);
    }

    @IsTest
    static void internalUserCannotAccessApplicantPortal() {
        ApplicantPortalController.testContactId = null;

        Boolean denied = false;

        Test.startTest();
        try {
            ApplicantPortalController.getMyProfile();
        } catch (AuraHandledException ex) {
            denied = true;
        }
        Test.stopTest();

        System.assert(
            denied,
            'Internal users without a portal Contact must be denied'
        );
    }

    private static CBApplicantFormDTO completeDraft(Id appId) {
        CBApplicantFormDTO f =
            ApplicantPortalController.getApplicationForm(appId);

        f.previousInstitution = 'Test School';
        f.board = 'CBSE';
        f.qualifyingExam = 'Class 12';
        f.passingYear = 2026;
        f.category = 'General';
        f.merit = 81;
        return f;
    }

    @IsTest
    static void draftSubmissionPreservesIdentityAndTimestamp() {
        ApplicantPortalController.testContactId = myContact();

        Application__c draft = [
            SELECT Id FROM Application__c
            WHERE Applicant__c = :myContact()
              AND Status__c = 'Draft' LIMIT 1
        ];

        CBApplicantFormDTO form = completeDraft(draft.Id);
        form.firstName = 'Ada Updated';

        Test.startTest();
        Id savedId = ApplicantPortalController.saveApplication(form);
        String message = ApplicantPortalController.submitApplication(savedId);
        Test.stopTest();

        System.assertEquals(draft.Id, savedId);
        System.assert(message.contains('submitted'));

        Application__c saved = [
            SELECT Id, Status__c, Submitted_At__c,
                   Application_Key__c, Previous_Institution__c
            FROM Application__c WHERE Id = :savedId
        ];
        System.assertEquals('Submitted', saved.Status__c);
        System.assertNotEquals(null, saved.Submitted_At__c);
        System.assertEquals('Test School', saved.Previous_Institution__c);
        System.assertEquals(
            'Ada Updated',
            [SELECT FirstName FROM Contact WHERE Id = :myContact()].FirstName
        );

        Datetime firstSubmitted = saved.Submitted_At__c;

        form = ApplicantPortalController.getApplicationForm(savedId);
        form.previousInstitution = 'Updated School';
        ApplicantPortalController.saveApplication(form);
        ApplicantPortalController.submitApplication(savedId);

        System.assertEquals(
            firstSubmitted,
            [SELECT Submitted_At__c FROM Application__c
             WHERE Id = :savedId].Submitted_At__c
        );
    }

    @IsTest
    static void correctionsKeepOriginalSubmissionOrder() {
        ApplicantPortalController.testContactId = myContact();

        Application__c draft = [
            SELECT Id FROM Application__c
            WHERE Applicant__c = :myContact()
              AND Status__c = 'Draft' LIMIT 1
        ];

        Datetime firstSubmitted = System.now().addDays(-4);

        update new Application__c(
            Id = draft.Id,
            Status__c = 'Needs Correction',
            Reason__c = 'Replace transcript',
            Submitted_At__c = firstSubmitted,
            Correction_Due_At__c = System.now().addDays(2)
        );

        CBApplicantFormDTO form = completeDraft(draft.Id);
        ApplicantPortalController.saveApplication(form);

        Test.startTest();
        String response =
            ApplicantPortalController.resubmitApplication(draft.Id);
        Test.stopTest();

        System.assert(response.contains('resubmitted'));

        Application__c corrected = [
            SELECT Status__c, Submitted_At__c, Reason__c,
                   Evidence_Verified__c, Last_Resubmitted_At__c
            FROM Application__c WHERE Id = :draft.Id
        ];

        System.assertEquals('Submitted', corrected.Status__c);
        System.assertEquals(firstSubmitted, corrected.Submitted_At__c);
        System.assertEquals(false, corrected.Evidence_Verified__c);
        System.assertEquals(null, corrected.Reason__c);
        System.assertNotEquals(null, corrected.Last_Resubmitted_At__c);
    }

    @IsTest
    static void withdrawalIsFinalAndPreservesApplication() {
        ApplicantPortalController.testContactId = myContact();

        Application__c draft = [
            SELECT Id FROM Application__c
            WHERE Applicant__c = :myContact()
              AND Status__c = 'Draft' LIMIT 1
        ];

        ApplicantPortalController.withdrawApplication(draft.Id);

        Application__c withdrawn = [
            SELECT Status__c, Withdrawn_At__c
            FROM Application__c WHERE Id = :draft.Id
        ];

        System.assertEquals('Withdrawn', withdrawn.Status__c);
        System.assertNotEquals(null, withdrawn.Withdrawn_At__c);

        Boolean refused = false;
        try {
            ApplicantPortalController.submitApplication(draft.Id);
        } catch (AuraHandledException e) {
            refused = true;
        }
        System.assert(refused, 'Withdrawn application cannot be submitted.');
    }

    @IsTest
    static void otherApplicantsRecordsAreProtected() {
        ApplicantPortalController.testContactId = myContact();

        Id otherId = [
            SELECT Id FROM Application__c
            WHERE Applicant__r.LastName = 'ApplicantPortalOther'
            LIMIT 1
        ].Id;

        Boolean denied = false;
        try {
            ApplicantPortalController.withdrawApplication(otherId);
        } catch (AuraHandledException e) {
            denied = true;
        }
        System.assert(denied, 'Cross-applicant withdrawal must be denied.');

        denied = false;
        try {
            ApplicantPortalController.getApplicationForm(otherId);
        } catch (AuraHandledException e) {
            denied = true;
        }
        System.assert(denied, 'Cross-applicant reading must be denied.');
    }


    @IsTest
    static void submittedEditsCannotRemoveRequiredInformation() {
        ApplicantPortalController.testContactId = myContact();

        Application__c draft = [
            SELECT Id FROM Application__c
            WHERE Applicant__c = :myContact()
              AND Status__c = 'Draft'
            LIMIT 1
        ];

        CBApplicantFormDTO form = completeDraft(draft.Id);

        Id appId = ApplicantPortalController.saveApplication(form);
        ApplicantPortalController.submitApplication(appId);

        CBApplicantFormDTO editForm =
            ApplicantPortalController.getApplicationForm(appId);

        editForm.previousInstitution = null;

        Boolean blocked = false;
        try {
            ApplicantPortalController.saveApplication(editForm);
        } catch (AuraHandledException e) {
            blocked = true;
        }

        System.assert(
            blocked,
            'Submitted applications cannot become incomplete.'
        );

        Application__c saved = [
            SELECT Status__c, Previous_Institution__c
            FROM Application__c WHERE Id = :appId
        ];

        System.assertEquals('Submitted', saved.Status__c);
        System.assertEquals(
            'Test School',
            saved.Previous_Institution__c
        );
    }

    @IsTest
    static void verifiedApplicationsCannotBeEdited() {
        ApplicantPortalController.testContactId = myContact();

        Application__c draft = [
            SELECT Id FROM Application__c
            WHERE Applicant__c = :myContact()
              AND Status__c = 'Draft'
            LIMIT 1
        ];

        update new Application__c(
            Id = draft.Id,
            Status__c = 'Submitted',
            Evidence_Verified__c = true,
            Submitted_At__c = System.now()
        );

        CBApplicantFormDTO form =
            ApplicantPortalController.getApplicationForm(draft.Id);

        form.previousInstitution = 'Unauthorized Change';

        Boolean blocked = false;
        try {
            ApplicantPortalController.saveApplication(form);
        } catch (AuraHandledException e) {
            blocked = true;
        }

        System.assert(
            blocked,
            'Evidence-verified applications must be locked.'
        );
    }

    private static void grantAdmissionsAccess() {
        PermissionSet ps = [
            SELECT Id FROM PermissionSet
            WHERE Name = 'CB_Admissions' LIMIT 1
        ];

        Id uid = UserInfo.getUserId();

        if ([SELECT COUNT() FROM PermissionSetAssignment
             WHERE AssigneeId = :uid
             AND PermissionSetId = :ps.Id] == 0) {
            System.runAs(new User(Id = uid)) {
                insert new PermissionSetAssignment(
                    AssigneeId = uid,
                    PermissionSetId = ps.Id
                );
            }
        }
    }

    private static Id submittedForReview() {
        ApplicantPortalController.testContactId = myContact();

        Application__c a = [
            SELECT Id FROM Application__c
            WHERE Applicant__c = :myContact()
              AND Status__c = 'Draft'
            LIMIT 1
        ];

        CBApplicantFormDTO form = completeDraft(a.Id);
        ApplicantPortalController.saveApplication(form);
        ApplicantPortalController.submitApplication(a.Id);

        return a.Id;
    }

    @IsTest
    static void admissionsCanSeeReviewQueue() {
        grantAdmissionsAccess();

        Id appId = submittedForReview();
        Boolean found = false;

        for (CBAdmissionsReviewDTO item :
             CBAdmissionsReviewService.getReviewQueue()) {
            if (item.applicationId == appId) {
                found = true;
                System.assertEquals('Submitted', item.status);
            }
        }

        System.assert(found, 'Submitted application must be visible.');
    }

    @IsTest
    static void admissionsCanRequestCorrection() {
        grantAdmissionsAccess();

        Id appId = submittedForReview();
        Datetime firstSubmission = [
            SELECT Submitted_At__c FROM Application__c
            WHERE Id = :appId
        ].Submitted_At__c;

        Test.startTest();
        CBAdmissionsReviewService.requestCorrection(
            appId,
            'Please upload a readable transcript.',
            System.now().addDays(3)
        );
        Test.stopTest();

        Application__c a = [
            SELECT Status__c, Reason__c,
                   Correction_Due_At__c, Submitted_At__c
            FROM Application__c WHERE Id = :appId
        ];

        System.assertEquals('Needs Correction', a.Status__c);
        System.assert(a.Reason__c.contains('transcript'));
        System.assertNotEquals(null, a.Correction_Due_At__c);
        System.assertEquals(firstSubmission, a.Submitted_At__c);
    }

    @IsTest
    static void admissionsCannotVerifyMissingEvidence() {
        grantAdmissionsAccess();

        Id appId = submittedForReview();
        Boolean denied = false;

        try {
            CBAdmissionsReviewService.verifyEvidence(appId);
        } catch (CBAdmissionsReviewService.ReviewException e) {
            denied = e.getMessage().contains('evidence');
        }

        System.assert(
            denied,
            'Evidence verification requires an attached file.'
        );
    }

    @IsTest
    static void admissionsVerificationUsesExistingScreening() {
        grantAdmissionsAccess();

        Id appId = submittedForReview();

        insert new ContentVersion(
            Title = 'Test Transcript',
            PathOnClient = 'transcript.txt',
            VersionData = Blob.valueOf('Sample test evidence'),
            FirstPublishLocationId = appId
        );

        Test.startTest();
        String response =
            CBAdmissionsReviewService.verifyEvidence(appId);
        Test.stopTest();

        System.assert(response.contains('Evidence verified'));

        Application__c a = [
            SELECT Status__c, Evidence_Verified__c,
                   Evidence_Verified_At__c,
                   Evidence_Verified_By__c
            FROM Application__c WHERE Id = :appId
        ];

        System.assertEquals(true, a.Evidence_Verified__c);
        System.assertEquals('Eligible', a.Status__c);
        System.assertNotEquals(null, a.Evidence_Verified_At__c);
        System.assertEquals(
            UserInfo.getUserId(), a.Evidence_Verified_By__c
        );
    }

    @IsTest
    static void admissionsRejectsInvalidCorrectionDetails() {
        grantAdmissionsAccess();

        Id appId = submittedForReview();
        Boolean denied = false;

        try {
            CBAdmissionsReviewService.requestCorrection(
                appId, '', System.now().addDays(2)
            );
        } catch (CBAdmissionsReviewService.ReviewException e) {
            denied = true;
        }

        System.assert(denied, 'Correction reason is required.');

        denied = false;
        try {
            CBAdmissionsReviewService.requestCorrection(
                appId, 'Missing transcript',
                System.now().addDays(-1)
            );
        } catch (CBAdmissionsReviewService.ReviewException e) {
            denied = true;
        }

        System.assert(denied, 'Correction deadline must be in future.');
    }


    private static Id createPrivateTestEvidence() {
        ContentVersion version = new ContentVersion(
            Title = 'Applicant Test Evidence',
            PathOnClient = 'evidence.pdf',
            VersionData = Blob.valueOf('Test document data')
        );
        insert version;

        return [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :version.Id
            LIMIT 1
        ].ContentDocumentId;
    }

    @IsTest
    static void applicantCanLinkOwnEvidence() {
        CBApplicantEvidenceService.testContactId = myContact();

        Application__c draft = [
            SELECT Id FROM Application__c
            WHERE Applicant__c = :myContact()
              AND Status__c = 'Draft'
            LIMIT 1
        ];

        Id documentId = createPrivateTestEvidence();

        Test.startTest();
        CBApplicantEvidenceService.linkEvidence(
            draft.Id, documentId
        );
        CBApplicantEvidenceService.linkEvidence(
            draft.Id, documentId
        );
        List<CBApplicantEvidenceDTO> files =
            CBApplicantEvidenceService.getMyEvidence(draft.Id);
        Test.stopTest();

        System.assertEquals(
            1, files.size(),
            'Re-linking the same document must not create duplicates.'
        );
        System.assertEquals(documentId, files[0].documentId);
        System.assertEquals(true, files[0].uploadedByMe);
    }

    @IsTest
    static void applicantCannotLinkEvidenceToAnotherApplication() {
        CBApplicantEvidenceService.testContactId = myContact();

        Id otherApplication = [
            SELECT Id FROM Application__c
            WHERE Applicant__r.LastName = 'ApplicantPortalOther'
            LIMIT 1
        ].Id;

        Id documentId = createPrivateTestEvidence();

        Boolean denied = false;

        try {
            CBApplicantEvidenceService.linkEvidence(
                otherApplication, documentId
            );
        } catch (AuraHandledException e) {
            denied = true;
        }

        System.assert(
            denied, 'Applicants cannot link files to other applications.'
        );
    }

    @IsTest
    static void evidenceIsLockedAfterOffer() {
        CBApplicantEvidenceService.testContactId = myContact();

        Id offeredApplication = [
            SELECT Id FROM Application__c
            WHERE Applicant__c = :myContact()
              AND Status__c = 'Offered'
            LIMIT 1
        ].Id;

        Boolean denied = false;

        try {
            CBApplicantEvidenceService.linkEvidence(
                offeredApplication,
                createPrivateTestEvidence()
            );
        } catch (AuraHandledException e) {
            denied = true;
        }

        System.assert(
            denied, 'Evidence must be locked after an offer.'
        );
    }

    @IsTest
    static void nonAdmissionsUserCannotReviewApplications() {
        User u = new User(
            Username = 'cb.noads.' +
                UserInfo.getOrganizationId() + '.' +
                String.valueOf(System.now().getTime()) +
                '@example.com',
            Email = 'cb-noads@example.com',
            Alias = 'cbnoads',
            LastName = 'No Admissions',
            ProfileId = UserInfo.getProfileId(),
            TimeZoneSidKey = 'Asia/Kolkata',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert u;

        Id appId = [
            SELECT Id FROM Application__c
            LIMIT 1
        ].Id;

        Integer denied = 0;

        System.runAs(u) {
            try {
                CBAdmissionsReviewService.getReviewQueue();
            } catch (CBAdmissionsReviewService.ReviewException e) {
                denied++;
            }

            try {
                CBAdmissionsReviewService.requestCorrection(
                    appId,
                    'Test correction',
                    System.now().addDays(2)
                );
            } catch (CBAdmissionsReviewService.ReviewException e) {
                denied++;
            }

            try {
                CBAdmissionsReviewService.verifyEvidence(appId);
            } catch (CBAdmissionsReviewService.ReviewException e) {
                denied++;
            }
        }

        System.assertEquals(
            3, denied,
            'All three staff endpoints must reject non-Admissions users.'
        );
    }

}