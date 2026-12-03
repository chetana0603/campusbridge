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
        ApplicantPortalController.ApplicantProfile profile =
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
        List<ApplicantPortalController.PoolOption> pools =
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
        List<ApplicantPortalController.ApplicationSummary> apps =
            ApplicantPortalController.getMyApplications();
        Test.stopTest();

        System.assertEquals(
            2,
            apps.size(),
            'The other applicant must not appear'
        );

        Map<String, ApplicantPortalController.ApplicationSummary>
            byStatus =
            new Map<String, ApplicantPortalController.ApplicationSummary>();

        for (ApplicantPortalController.ApplicationSummary app : apps) {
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

        List<ApplicantPortalController.ApplicationSummary> apps =
            ApplicantPortalController.getMyApplications();

        for (ApplicantPortalController.ApplicationSummary app : apps) {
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

        for (ApplicantPortalController.ApplicationSummary app : apps) {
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
}