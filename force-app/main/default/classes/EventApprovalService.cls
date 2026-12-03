/**
 * EventApprovalService - an event only opens for registration after the Dean approves it.
 * 1. The event coordinator builds an event as Draft and submits it: Draft -> Pending Approval.
 * 2. The Dean (or Registrar) approves it: Pending Approval -> Open, so students can register. A rejection sends it back to Draft.
 * 3. Only people with the right role can do each step, and each step only works from the right status.
 * 4. Repeating a step that has already happened changes nothing.
 */
public with sharing class EventApprovalService {

    public class ApprovalException extends Exception {}

    public static String submit(Id eventId) {
        if (!hasRole(new Set<String>{'CB_Event_Coordinator', 'CB_Registrar'})) { throw new ApprovalException('Only the event coordinator can submit an event for approval.'); }
        University_Event__c ev = load(eventId);
        if (ev.Status__c == 'Pending Approval') { return ev.Name + ' is already waiting for the Dean.'; }
        if (ev.Status__c != 'Draft') { throw new ApprovalException(ev.Name + ' is ' + ev.Status__c + ', so it cannot be submitted.'); }
        if (ev.Starts_At__c == null || ev.Starts_At__c <= System.now()) { throw new ApprovalException('Give the event a start time in the future first.'); }
        if (ev.Capacity__c == null || ev.Capacity__c < 1) { throw new ApprovalException('Give the event a capacity of at least 1 first.'); }
        update new University_Event__c(Id = ev.Id, Status__c = 'Pending Approval');
        return ev.Name + ' was sent to the Dean for approval.';
    }

    public static String decide(Id eventId, Boolean approve) {
        if (!hasRole(new Set<String>{'CB_Dean', 'CB_Registrar'})) { throw new ApprovalException('Only the Dean can approve or reject an event.'); }
        University_Event__c ev = load(eventId);
        if (ev.Status__c == 'Open' && approve == true) { return ev.Name + ' is already approved and open.'; }
        if (ev.Status__c != 'Pending Approval') { throw new ApprovalException(ev.Name + ' is ' + ev.Status__c + ', not waiting for approval.'); }
        if (approve == true) {
            if (ev.Starts_At__c <= System.now()) { throw new ApprovalException('The event start time has already passed. Ask the coordinator to change it first.'); }
            update new University_Event__c(Id = ev.Id, Status__c = 'Open');
            return ev.Name + ' is approved and now open for registration.';
        }
        update new University_Event__c(Id = ev.Id, Status__c = 'Draft');
        return ev.Name + ' was sent back to the coordinator.';
    }

    private static University_Event__c load(Id eventId) {
        List<University_Event__c> rows = [SELECT Id, Name, Status__c, Starts_At__c, Capacity__c FROM University_Event__c WHERE Id = :eventId FOR UPDATE];
        if (rows.isEmpty()) { throw new ApprovalException('Event not found.'); }
        return rows[0];
    }

    private static Boolean hasRole(Set<String> names) {
        Id me = UserInfo.getUserId();
        try { return [SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :me AND PermissionSet.Name IN :names] > 0; }
        catch (Exception e) { return false; }
    }
}