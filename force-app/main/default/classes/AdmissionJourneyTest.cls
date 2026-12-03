/**
 * AdmissionJourneyTest - proves the admissions services do what they claim.
 * Every test builds its own small data set (never touches your real data) and checks one behaviour.
 */
@IsTest
private class AdmissionJourneyTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Test Campus', Code__c = 'TC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Test Dept', Code__c = 'TD', Active__c = true);
        insert dept;
        Program__c prog = new Program__c(Name = 'Test Program', Code__c = 'TP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Test Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'TP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Test Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'TEST-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;
        Admission_Pool__c pool = new Admission_Pool__c(Program_Intake__c = intake.Id, Route_Code__c = 'GEN', Capacity__c = 2,
            Ranking_Direction__c = 'Higher First', Minimum_Eligible__c = 40, Maximum_Eligible__c = 100, Pool_Key__c = 'TEST-POOL');
        insert pool;

        // 4 eligible (92, 88, 81, 75), 1 not verified (95, must never be ranked)
        List<String> names = new List<String>{'Alpha', 'Bravo', 'Charlie', 'Delta', 'Echo'};
        List<Decimal> merits = new List<Decimal>{92, 88, 81, 75, 95};
        List<Contact> cs = new List<Contact>();
        for (Integer i = 0; i < 5; i++) {
            cs.add(new Contact(FirstName = names[i], LastName = 'Applicant' + names[i], Email = 'test' + i + '@example.com'));
        }
        insert cs;
        List<Application__c> apps = new List<Application__c>();
        for (Integer i = 0; i < 5; i++) {
            apps.add(new Application__c(Pool__c = pool.Id, Applicant__c = cs[i].Id, Merit_Value__c = merits[i],
                Evidence_Verified__c = i != 4, Status__c = i == 4 ? 'Submitted' : 'Eligible',
                Submitted_At__c = Datetime.newInstance(2026, 11, 2 + i, 10, 0, 0), Stage_Entered_At__c = System.now(),
                Application_Key__c = cs[i].Id + '-' + intake.Id));
        }
        insert apps;
    }

    private static Admission_Pool__c pool() {
        return [SELECT Id, Program_Intake__c FROM Admission_Pool__c WHERE Pool_Key__c = 'TEST-POOL'];
    }

    private static Map<String, String> statusByName() {
        Map<String, String> m = new Map<String, String>();
        for (Application__c a : [SELECT Applicant__r.FirstName, Status__c FROM Application__c]) { m.put(a.Applicant__r.FirstName, a.Status__c); }
        return m;
    }

    @IsTest
    static void allocationRanksByMeritAndWaitlistsTheRest() {
        Test.startTest();
        AdmissionService.allocate(pool().Id);
        String again = AdmissionService.allocate(pool().Id);       // second run must change nothing
        Test.stopTest();
        Map<String, String> s = statusByName();
        System.assertEquals('Offered', s.get('Alpha'), 'Highest merit gets a seat');
        System.assertEquals('Offered', s.get('Bravo'), 'Second highest gets a seat');
        System.assertEquals('Waitlisted', s.get('Charlie'));
        System.assertEquals('Waitlisted', s.get('Delta'));
        System.assertEquals('Submitted', s.get('Echo'), 'Unverified applicant never competes, even with the best merit');
        System.assertEquals(2, [SELECT COUNT() FROM Admission_Offer__c WHERE Status__c = 'Issued']);
        System.assert(again.startsWith('Offered 0, newly waitlisted 0'), 'Running twice changes nothing: ' + again);
    }

    @IsTest
    static void decliningPassesTheSeatToTheNextWaitlistedApplicant() {
        AdmissionService.allocate(pool().Id);
        Admission_Offer__c bravo = [SELECT Id FROM Admission_Offer__c WHERE Application__r.Applicant__r.FirstName = 'Bravo'];
        Test.startTest();
        AdmissionService.decline(bravo.Id);
        AdmissionService.decline(bravo.Id);                         // declining twice is harmless
        Test.stopTest();
        Map<String, String> s = statusByName();
        System.assertEquals('Closed', s.get('Bravo'));
        System.assertEquals('Offered', s.get('Charlie'), 'Next on the waitlist is offered the freed seat');
        System.assertEquals('Waitlisted', s.get('Delta'));
    }

    @IsTest
    static void acceptThenEnrollGivesPrnAndSrnOnce() {
        AdmissionService.allocate(pool().Id);
        List<Admission_Offer__c> offers = [SELECT Id FROM Admission_Offer__c ORDER BY Application__r.Merit_Value__c DESC];
        Test.startTest();
        for (Admission_Offer__c o : offers) { AdmissionService.accept(o.Id); }
        for (Admission_Offer__c o : offers) { EnrollmentService.completeEnrollment(o.Id); }
        for (Admission_Offer__c o : offers) { EnrollmentService.completeEnrollment(o.Id); }   // again: must not duplicate
        Integer issued = EnrollmentService.finalizeRoster(pool().Program_Intake__c);
        Integer issuedAgain = EnrollmentService.finalizeRoster(pool().Program_Intake__c);
        Test.stopTest();
        System.assertEquals(2, [SELECT COUNT() FROM Program_Enrollment__c], 'One enrollment per offer, no duplicates');
        System.assertEquals(2, issued);
        System.assertEquals(0, issuedAgain, 'SRNs are only given once');
        List<Program_Enrollment__c> pes = [SELECT SRN__c, Student__r.Personal_registration_no__c, Student__r.LastName FROM Program_Enrollment__c ORDER BY SRN__c];
        System.assertEquals('TCUG26TP001', pes[0].SRN__c, 'SRN numbering is alphabetical by surname');
        System.assertEquals('TCUG26TP002', pes[1].SRN__c);
        System.assertEquals('ApplicantAlpha', pes[0].Student__r.LastName);
        System.assert(pes[0].Student__r.Personal_registration_no__c.startsWith('TC26'), 'PRN uses campus + year');
        System.assertEquals('Enrolled', statusByName().get('Alpha'));
    }

    @IsTest
    static void enrollingAnOfferThatWasNeverAcceptedIsRefused() {
        AdmissionService.allocate(pool().Id);
        Admission_Offer__c o = [SELECT Id FROM Admission_Offer__c LIMIT 1];
        Boolean refused = false;
        try { EnrollmentService.completeEnrollment(o.Id); } catch (EnrollmentService.EnrollmentException e) { refused = true; }
        System.assert(refused, 'Only an accepted offer can be enrolled');
    }

    @IsTest
    static void acceptingAfterTheDeadlineExpiresTheOffer() {
        AdmissionService.allocate(pool().Id);
        Admission_Offer__c o = [SELECT Id FROM Admission_Offer__c ORDER BY Application__r.Merit_Value__c DESC LIMIT 1];
        o.Accept_By__c = System.now().addHours(-1);
        update o;
        Boolean refused = false;
        try { AdmissionService.accept(o.Id); } catch (AdmissionService.AdmissionException e) { refused = true; }
        System.assert(refused, 'A late accept is refused');
        System.assertEquals('Expired', [SELECT Status__c FROM Admission_Offer__c WHERE Id = :o.Id].Status__c);
        System.assertEquals('Offered', statusByName().get('Charlie'), 'The freed seat goes to the waitlist');
    }

    @IsTest
    static void expiryBatchReleasesOverdueOffers() {
        AdmissionService.allocate(pool().Id);
        List<Admission_Offer__c> offers = [SELECT Id FROM Admission_Offer__c];
        for (Admission_Offer__c o : offers) { o.Accept_By__c = System.now().addHours(-2); }
        update offers;
        Test.startTest();
        Database.executeBatch(new OfferExpiryBatch(), 25);
        Test.stopTest();
        System.assertEquals(2, [SELECT COUNT() FROM Admission_Offer__c WHERE Status__c = 'Expired']);
        System.assertEquals(2, [SELECT COUNT() FROM Admission_Offer__c WHERE Status__c = 'Issued'], 'Two new offers went to the waitlist');
    }

    @IsTest
    static void allocationBatchOffersSeatsOnceApplicationsHaveClosed() {
        Program_Intake__c intake = [SELECT Id FROM Program_Intake__c];
        intake.Applications_Close__c = System.now().addDays(-1);
        update intake;
        Test.startTest();
        Database.executeBatch(new AllocationBatch(), 1);
        Test.stopTest();
        System.assertEquals(2, [SELECT COUNT() FROM Admission_Offer__c WHERE Status__c = 'Issued'], 'Seats are offered automatically after the close date');
        System.assertEquals('Offers In Progress', [SELECT Status__c FROM Program_Intake__c WHERE Id = :intake.Id].Status__c);
    }

    @IsTest
    static void allocationBatchDoesNothingBeforeTheCloseDate() {
        Program_Intake__c intake = [SELECT Id FROM Program_Intake__c];
        intake.Applications_Close__c = System.now().addDays(1);
        update intake;
        Test.startTest();
        Database.executeBatch(new AllocationBatch(), 1);
        Test.stopTest();
        System.assertEquals(0, [SELECT COUNT() FROM Admission_Offer__c]);
    }

    @IsTest
    static void identifiersAreNeverDuplicated() {
        List<Integer> a = IdentifierService.reserve('TEST-SCOPE', 3);
        List<Integer> b = IdentifierService.reserve('TEST-SCOPE', 2);
        System.assertEquals(new List<Integer>{1, 2, 3}, a);
        System.assertEquals(new List<Integer>{4, 5}, b);
        System.assertEquals('TC2600007', IdentifierService.formatPrn('TC', 2026, 7));
        System.assertEquals('TCUG26TP012', IdentifierService.formatSrn('TC', 'UG', 2026, 'TP', 12));
    }

    @IsTest
    static void sameNotificationIsOnlyQueuedOnce() {
        Contact c = [SELECT Id, Email FROM Contact LIMIT 1];
        Test.startTest();
        NotificationService.Request r = new NotificationService.Request('Offer', c.Id, c.Email, 'Subject', 'Body', 'TEST|ONE');
        NotificationService.queueOne(r);
        NotificationService.queueOne(r);
        Test.stopTest();
        System.assertEquals(1, [SELECT COUNT() FROM Notification_Work__c WHERE Event_Key__c = 'TEST|ONE']);
    }

    @IsTest
    static void flowActionsCallTheSameServices() {
        AdmissionActions.Req req = new AdmissionActions.Req();
        req.recordId = pool().Id;
        List<AdmissionActions.Res> res = AdmissionActions.allocate(new List<AdmissionActions.Req>{req});
        System.assert(res[0].message.startsWith('Offered 2'), res[0].message);
        Admission_Offer__c o = [SELECT Id FROM Admission_Offer__c LIMIT 1];
        AdmissionActions.Req r2 = new AdmissionActions.Req();
        r2.recordId = o.Id; r2.decision = 'Accept';
        List<AdmissionActions.Res> res2 = AdmissionRespondAction.respond(new List<AdmissionActions.Req>{r2});
        System.assert(res2[0].message.startsWith('Offer accepted'));
        EnrollmentCompleteAction.complete(new List<AdmissionActions.Req>{r2});
        System.assertEquals(1, [SELECT COUNT() FROM Program_Enrollment__c]);
    }

    @IsTest
    static void portalRejectsClosedIntakeAndAcceptsOpenIntake() {
        Admission_Pool__c p = pool();

        update new Program_Intake__c(
            Id = p.Program_Intake__c,
            Status__c = 'Enrollment Closed',
            Applications_Open__c = System.now().addDays(-1),
            Applications_Close__c = System.now().addDays(5)
        );

        Contact applicant = new Contact(
            LastName = 'ClosedIntakeCheck'
        );
        insert applicant;

        try {
            PortalService.submitApplication(p.Id, 81, applicant.Id);
            System.assert(false, 'Closed intake must be rejected');
        } catch (PortalService.PortalException e) {
            System.assert(
                e.getMessage().contains('not accepting'),
                e.getMessage()
            );
        }

        System.assertEquals(
            0,
            [SELECT COUNT() FROM Application__c
             WHERE Applicant__c = :applicant.Id]
        );

        update new Program_Intake__c(
            Id = p.Program_Intake__c,
            Status__c = 'Open'
        );

        String response = PortalService.submitApplication(
            p.Id, 81, applicant.Id
        );

        System.assert(
            response.startsWith('Application submitted'),
            response
        );

        System.assertEquals(
            1,
            [SELECT COUNT() FROM Application__c
             WHERE Applicant__c = :applicant.Id]
        );
    }
}