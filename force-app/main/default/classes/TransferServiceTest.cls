/** TransferServiceTest - uses the demo intakes already in the org; everything is rolled back after each test. */
@IsTest(SeeAllData=true)
private class TransferServiceTest {

    private static Program_Intake__c source() { return [SELECT Id FROM Program_Intake__c WHERE Intake_Code__c = 'CSE-2026-A' LIMIT 1]; }
    private static Program_Intake__c target() {
        Program_Intake__c t = [SELECT Id, Capacity__c FROM Program_Intake__c WHERE Intake_Code__c != 'CSE-2026-A' LIMIT 1];
        update new Program_Intake__c(Id = t.Id, Capacity__c = 99999);
        return t;
    }
    private static Program_Enrollment__c student(String last) {
        Contact c = new Contact(FirstName = 'Tia', LastName = last, Email = last.toLowerCase() + '@example.com');
        insert c;
        Program_Enrollment__c pe = new Program_Enrollment__c(Student__c = c.Id, Intake__c = source().Id, Status__c = 'Active',
            Enrollment_type__c = 'Primary', Starts_On__c = Date.today().addYears(-1), Ends_On__c = Date.today().addYears(3));
        insert pe;
        return pe;
    }

    @IsTest
    static void submitFilesAPendingRequestOnlyOnce() {
        Program_Enrollment__c pe = student('TrfOne');
        Id t = target().Id;
        String first = TransferService.submit(pe.Id, t, 'Better fit');
        String second = TransferService.submit(pe.Id, t, 'Better fit');
        System.assert(first.contains('submitted'), first);
        System.assert(second.contains('already pending'), second);
        System.assertEquals(1, [SELECT COUNT() FROM Program_Change_Request__c WHERE Enrollment__c = :pe.Id]);
    }

    @IsTest
    static void lowCgpaIsRefused() {
        Program_Enrollment__c pe = student('TrfTwo');
        update new Program_Enrollment__c(Id = pe.Id, CGPA__c = 4.5);
        Boolean refused = false;
        try { TransferService.submit(pe.Id, target().Id, 'Reason'); } catch (TransferService.TransferException e) { refused = e.getMessage().contains('below the minimum'); }
        System.assert(refused);
    }

    @IsTest
    static void sameIntakeAndMissingReasonAreRefused() {
        Program_Enrollment__c pe = student('TrfThree');
        Boolean sameRefused = false; Boolean reasonRefused = false;
        try { TransferService.submit(pe.Id, source().Id, 'Reason'); } catch (TransferService.TransferException e) { sameRefused = e.getMessage().contains('already in that intake'); }
        try { TransferService.submit(pe.Id, target().Id, ' '); } catch (TransferService.TransferException e) { reasonRefused = e.getMessage().contains('reason'); }
        System.assert(sameRefused);
        System.assert(reasonRefused);
    }

    @IsTest
    static void aFullTargetIsRefused() {
        Program_Enrollment__c pe = student('TrfFour');
        Program_Intake__c t = target();
        update new Program_Intake__c(Id = t.Id, Capacity__c = 0);
        Boolean refused = false;
        try { TransferService.submit(pe.Id, t.Id, 'Reason'); } catch (TransferService.TransferException e) { refused = e.getMessage().contains('no free seat'); }
        System.assert(refused);
    }

    @IsTest
    static void approveMovesTheStudentAndIsRepeatSafe() {
        Program_Enrollment__c pe = student('TrfFive');
        Id t = target().Id;
        TransferService.submit(pe.Id, t, 'Better fit');
        Id reqId = [SELECT Id FROM Program_Change_Request__c WHERE Enrollment__c = :pe.Id].Id;
        String msg = TransferService.approve(reqId, 'Approved by HOD');
        String again = TransferService.approve(reqId, 'Approved by HOD');
        System.assert(msg.contains('approved'), msg);
        System.assert(again.contains('already been completed'), again);
        System.assertEquals('Transferred', [SELECT Status__c FROM Program_Enrollment__c WHERE Id = :pe.Id].Status__c);
        List<Program_Enrollment__c> fresh = [SELECT Intake__c, Status__c FROM Program_Enrollment__c WHERE Origin_Key__c = :('TRANSFER|' + reqId)];
        System.assertEquals(1, fresh.size());
        System.assertEquals(t, fresh[0].Intake__c);
        System.assertEquals('Active', fresh[0].Status__c);
        System.assertEquals('Completed', [SELECT Status__c FROM Program_Change_Request__c WHERE Id = :reqId].Status__c);
    }

    @IsTest
    static void rejectNeedsAReasonAndChangesNothingElse() {
        Program_Enrollment__c pe = student('TrfSix');
        TransferService.submit(pe.Id, target().Id, 'Better fit');
        Id reqId = [SELECT Id FROM Program_Change_Request__c WHERE Enrollment__c = :pe.Id].Id;
        Boolean refused = false;
        try { TransferService.reject(reqId, ''); } catch (TransferService.TransferException e) { refused = true; }
        System.assert(refused);
        TransferService.reject(reqId, 'Seat reserved for scholars');
        System.assertEquals('Rejected', [SELECT Status__c FROM Program_Change_Request__c WHERE Id = :reqId].Status__c);
        System.assertEquals('Active', [SELECT Status__c FROM Program_Enrollment__c WHERE Id = :pe.Id].Status__c);
    }

    @IsTest
    static void theButtonActionsReturnMessages() {
        Program_Enrollment__c pe = student('TrfSeven');
        TransferSubmitAction.Req r = new TransferSubmitAction.Req();
        r.enrollmentId = pe.Id; r.targetIntakeId = target().Id; r.reason = 'Better fit';
        List<TransferSubmitAction.Res> res = TransferSubmitAction.submit(new List<TransferSubmitAction.Req>{r});
        System.assertEquals(true, res[0].success, res[0].message);
        TransferSubmitAction.Req d = new TransferSubmitAction.Req();
        d.requestId = [SELECT Id FROM Program_Change_Request__c WHERE Enrollment__c = :pe.Id].Id; d.decision = 'Reject'; d.notes = 'No seat policy';
        List<TransferSubmitAction.Res> res2 = TransferDecideAction.decide(new List<TransferSubmitAction.Req>{d});
        System.assertEquals(true, res2[0].success, res2[0].message);
    }
}