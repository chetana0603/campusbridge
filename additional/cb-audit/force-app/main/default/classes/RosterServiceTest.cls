/** RosterServiceTest - the roster closes by itself only when every offer is settled. */
@IsTest
private class RosterServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Ros Campus', Code__c = 'TC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Ros Dept', Code__c = 'TD', Active__c = true);
        insert dept;
        Program__c prog = new Program__c(Name = 'Ros Program', Code__c = 'TP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Ros Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'TP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Ros Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'ROS-2026', Capacity__c = 10, Status__c = 'Offers In Progress');
        insert intake;
        Admission_Pool__c pool = new Admission_Pool__c(Program_Intake__c = intake.Id, Route_Code__c = 'GEN', Capacity__c = 2,
            Ranking_Direction__c = 'Higher First', Minimum_Eligible__c = 40, Maximum_Eligible__c = 100, Pool_Key__c = 'ROS-POOL');
        insert pool;
        List<String> names = new List<String>{'Alpha', 'Bravo', 'Charlie'};
        List<Decimal> merits = new List<Decimal>{92, 88, 81};
        List<Contact> cs = new List<Contact>();
        for (Integer i = 0; i < 3; i++) { cs.add(new Contact(FirstName = names[i], LastName = 'Roster' + names[i], Email = 'ros' + i + '@example.com')); }
        insert cs;
        List<Application__c> apps = new List<Application__c>();
        for (Integer i = 0; i < 3; i++) {
            apps.add(new Application__c(Pool__c = pool.Id, Applicant__c = cs[i].Id, Merit_Value__c = merits[i], Evidence_Verified__c = true, Status__c = 'Eligible',
                Submitted_At__c = Datetime.newInstance(2026, 11, 2 + i, 10, 0, 0), Stage_Entered_At__c = System.now(), Application_Key__c = cs[i].Id + '-' + intake.Id));
        }
        insert apps;
    }

    private static Id poolId() { return [SELECT Id FROM Admission_Pool__c WHERE Pool_Key__c = 'ROS-POOL'].Id; }
    private static Id intakeId() { return [SELECT Id FROM Program_Intake__c WHERE Intake_Code__c = 'ROS-2026'].Id; }

    /** Allocates, then makes both offered students accept and enrol (the third stays waitlisted). */
    private static void everyoneEnrols() {
        AdmissionService.allocate(poolId());
        List<Admission_Offer__c> offers = [SELECT Id FROM Admission_Offer__c];
        for (Admission_Offer__c o : offers) { AdmissionService.accept(o.Id); }
        for (Admission_Offer__c o : offers) { EnrollmentService.completeEnrollment(o.Id); }
    }

    @IsTest
    static void waitsWhileAnOfferIsStillOpen() {
        AdmissionService.allocate(poolId());
        List<Admission_Offer__c> offers = [SELECT Id FROM Admission_Offer__c ORDER BY Application__r.Merit_Value__c DESC];
        AdmissionService.accept(offers[0].Id);
        EnrollmentService.completeEnrollment(offers[0].Id);       // the other offer is still Issued
        String msg = RosterService.finalizeIfDone(intakeId());
        System.assert(msg.startsWith('Not yet'), msg);
        System.assertEquals('Offers In Progress', [SELECT Status__c FROM Program_Intake__c WHERE Id = :intakeId()].Status__c);
    }

    @IsTest
    static void closesAndIssuesSrnsWhenEveryOfferIsSettled() {
        everyoneEnrols();
        String msg = RosterService.finalizeIfDone(intakeId());
        System.assert(msg.contains('Roster finalized: 2'), msg);
        System.assertEquals('Enrollment Closed', [SELECT Status__c FROM Program_Intake__c WHERE Id = :intakeId()].Status__c);
        System.assertEquals(2, [SELECT COUNT() FROM Program_Enrollment__c WHERE SRN__c != null]);
    }

    @IsTest
    static void runningAgainChangesNothing() {
        everyoneEnrols();
        RosterService.finalizeIfDone(intakeId());
        String again = RosterService.finalizeIfDone(intakeId());
        System.assert(again.contains('already finalized'), again);
        System.assertEquals(2, [SELECT COUNT() FROM Program_Enrollment__c WHERE SRN__c != null]);
    }

    @IsTest
    static void nothingEnrolledMeansNothingToFinalize() {
        String msg = RosterService.finalizeIfDone(intakeId());
        System.assert(msg.contains('no student is enrolled'), msg);
        System.assertEquals('Offers In Progress', [SELECT Status__c FROM Program_Intake__c WHERE Id = :intakeId()].Status__c);
    }

    @IsTest
    static void theHourlyBatchClosesTheIntake() {
        everyoneEnrols();
        Test.startTest();
        Database.executeBatch(new RosterBatch(), 1);
        Test.stopTest();
        System.assertEquals('Enrollment Closed', [SELECT Status__c FROM Program_Intake__c WHERE Id = :intakeId()].Status__c);
        System.assertEquals(2, [SELECT COUNT() FROM Program_Enrollment__c WHERE SRN__c != null]);
    }

    @IsTest
    static void theButtonReturnsTheSameMessage() {
        everyoneEnrols();
        AdmissionActions.Req r = new AdmissionActions.Req();
        r.recordId = intakeId();
        List<AdmissionActions.Res> res = RosterFinalizeAction.finalizeRoster(new List<AdmissionActions.Req>{r});
        System.assert(res[0].message.contains('Roster finalized'), res[0].message);
    }
}