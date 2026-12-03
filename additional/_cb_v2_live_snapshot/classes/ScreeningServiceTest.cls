/** ScreeningServiceTest - new applications are sorted automatically before ranking. */
@IsTest
private class ScreeningServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Scr Campus', Code__c = 'SC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Scr Dept', Code__c = 'SD', Active__c = true);
        insert dept;
        Program__c prog = new Program__c(Name = 'Scr Program', Code__c = 'SP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Scr Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'SP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Scr Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'SCR-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;
        Admission_Pool__c pool = new Admission_Pool__c(Program_Intake__c = intake.Id, Route_Code__c = 'GEN', Capacity__c = 5,
            Ranking_Direction__c = 'Higher First', Minimum_Eligible__c = 50, Maximum_Eligible__c = 100, Pool_Key__c = 'SCR-POOL');
        insert pool;
        // Ann 80 verified, Ben 30 verified (too low), Cy 70 NOT verified, Dee verified but no merit
        List<String> names = new List<String>{'Ann', 'Ben', 'Cy', 'Dee'};
        List<Decimal> merits = new List<Decimal>{80, 30, 70, null};
        List<Boolean> verified = new List<Boolean>{true, true, false, true};
        List<Contact> cs = new List<Contact>();
        for (Integer i = 0; i < 4; i++) { cs.add(new Contact(FirstName = names[i], LastName = 'Screen' + names[i], Email = 'scr' + i + '@example.com')); }
        insert cs;
        List<Application__c> apps = new List<Application__c>();
        for (Integer i = 0; i < 4; i++) {
            apps.add(new Application__c(Pool__c = pool.Id, Applicant__c = cs[i].Id, Merit_Value__c = merits[i], Evidence_Verified__c = verified[i], Status__c = 'Submitted',
                Submitted_At__c = Datetime.newInstance(2026, 11, 2 + i, 10, 0, 0), Stage_Entered_At__c = System.now(), Application_Key__c = cs[i].Id + '-' + intake.Id));
        }
        insert apps;
    }

    private static Id poolId() { return [SELECT Id FROM Admission_Pool__c WHERE Pool_Key__c = 'SCR-POOL'].Id; }
    private static Map<String, Application__c> byName() {
        Map<String, Application__c> m = new Map<String, Application__c>();
        for (Application__c a : [SELECT Applicant__r.FirstName, Status__c, Reason__c FROM Application__c]) { m.put(a.Applicant__r.FirstName, a); }
        return m;
    }

    @IsTest
    static void screeningSortsVerifiedApplicationsAndLeavesTheRest() {
        String msg = ScreeningService.screenPool(poolId());
        Map<String, Application__c> m = byName();
        System.assertEquals('Eligible', m.get('Ann').Status__c);
        System.assertEquals('Rejected', m.get('Ben').Status__c);
        System.assert(m.get('Ben').Reason__c.contains('below the minimum'), m.get('Ben').Reason__c);
        System.assertEquals('Submitted', m.get('Cy').Status__c, 'Unverified applications are left alone');
        System.assertEquals('Needs Correction', m.get('Dee').Status__c);
        System.assert(msg.contains('1 eligible, 1 rejected, 1 need correction'), msg);
    }

    @IsTest
    static void screeningTwiceChangesNothing() {
        ScreeningService.screenPool(poolId());
        String again = ScreeningService.screenPool(poolId());
        System.assertEquals('Nothing new to screen.', again);
    }

    @IsTest
    static void rejectedApplicantsAreEmailedOnce() {
        ScreeningService.screenPool(poolId());
        ScreeningService.screenPool(poolId());
        System.assertEquals(2, [SELECT COUNT() FROM Notification_Work__c WHERE Event_Key__c LIKE 'SCREEN|%'], 'One for the rejection and one for the correction');
    }

    @IsTest
    static void allocationScreensFirstThenOffersASeat() {
        String msg = AdmissionService.allocate(poolId());
        Map<String, Application__c> m = byName();
        System.assertEquals('Offered', m.get('Ann').Status__c, 'Screened to Eligible and offered in the same run');
        System.assertEquals('Rejected', m.get('Ben').Status__c);
        System.assert(msg.contains('Screening:'), msg);
    }
}