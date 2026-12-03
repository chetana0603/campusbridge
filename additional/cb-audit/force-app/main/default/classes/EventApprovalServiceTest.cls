/** EventApprovalServiceTest - submit, approve, reject, and who may do each. */
@IsTest
private class EventApprovalServiceTest {

    @TestSetup
    static void makeData() {
        insert new University_Event__c(Name = 'Approval Fest', Capacity__c = 10, Price__c = 100, Starts_At__c = System.now().addDays(30), Status__c = 'Draft');
    }

    private static Id ev() { return [SELECT Id FROM University_Event__c WHERE Name = 'Approval Fest'].Id; }
    private static String status() { return [SELECT Status__c FROM University_Event__c WHERE Name = 'Approval Fest'].Status__c; }
    private static void give(String psName) {
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = :psName];
        System.runAs(new User(Id = UserInfo.getUserId())) { insert new PermissionSetAssignment(AssigneeId = UserInfo.getUserId(), PermissionSetId = ps.Id); }
    }

    @IsTest
    static void aPersonWithoutTheRoleCannotSubmitOrApprove() {
        Boolean a = false; Boolean b = false;
        try { EventApprovalService.submit(ev()); } catch (EventApprovalService.ApprovalException e) { a = e.getMessage().contains('coordinator'); }
        try { EventApprovalService.decide(ev(), true); } catch (EventApprovalService.ApprovalException e) { b = e.getMessage().contains('Dean'); }
        System.assert(a && b);
        System.assertEquals('Draft', status());
    }

    @IsTest
    static void theFullApprovalPathOpensTheEvent() {
        give('CB_Event_Coordinator');
        give('CB_Dean');
        System.assert(EventApprovalService.submit(ev()).contains('sent to the Dean'));
        System.assertEquals('Pending Approval', status());
        System.assert(EventApprovalService.submit(ev()).contains('already waiting'), 'submitting twice changes nothing');
        System.assert(EventApprovalService.decide(ev(), true).contains('now open'));
        System.assertEquals('Open', status());
        System.assert(EventApprovalService.decide(ev(), true).contains('already approved'), 'approving twice changes nothing');
    }

    @IsTest
    static void aRejectionSendsItBackToDraft() {
        give('CB_Event_Coordinator');
        give('CB_Dean');
        EventApprovalService.submit(ev());
        EventApprovalService.decide(ev(), false);
        System.assertEquals('Draft', status());
    }

    @IsTest
    static void anIncompleteEventCannotBeSubmitted() {
        give('CB_Event_Coordinator');
        update new University_Event__c(Id = ev(), Capacity__c = 0);
        Boolean refused = false;
        try { EventApprovalService.submit(ev()); } catch (EventApprovalService.ApprovalException e) { refused = e.getMessage().contains('capacity'); }
        System.assert(refused);
    }
}