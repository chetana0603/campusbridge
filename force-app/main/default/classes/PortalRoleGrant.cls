/**
 * PortalRoleGrant - when a person is enrolled, their portal login becomes a student login:
 * CB_Student is added and CB_Applicant is removed. It runs in the background (a Queueable) because permission set
 * changes cannot share a transaction with ordinary record changes. A failure here never blocks enrollment.
 */
public without sharing class PortalRoleGrant implements Queueable {
    private Id contactId;
    public PortalRoleGrant(Id contactId) { this.contactId = contactId; }

    public static void enqueue(Id contactId) {
        if (contactId != null && Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new PortalRoleGrant(contactId));
        }
    }

    public void execute(QueueableContext ctx) {
        try {
            List<User> users = [SELECT Id FROM User WHERE ContactId = :contactId AND IsActive = true];
            if (users.isEmpty()) { return; }
            List<PermissionSet> sets = [SELECT Id, Name FROM PermissionSet WHERE Name IN ('CB_Student', 'CB_Applicant')];
            Id studentId; Id applicantId;
            for (Integer i = 0; i < sets.size(); i++) {
                if (sets[i].Name == 'CB_Student') { studentId = sets[i].Id; }
                if (sets[i].Name == 'CB_Applicant') { applicantId = sets[i].Id; }
            }
            if (studentId == null) { return; }
            Set<Id> userIds = new Set<Id>();
            for (Integer i = 0; i < users.size(); i++) { userIds.add(users[i].Id); }
            List<PermissionSetAssignment> have = [SELECT Id, AssigneeId, PermissionSetId FROM PermissionSetAssignment
                                                  WHERE AssigneeId IN :userIds AND PermissionSetId IN :sets];
            Set<String> haveStudent = new Set<String>();
            List<PermissionSetAssignment> removeApplicant = new List<PermissionSetAssignment>();
            for (Integer i = 0; i < have.size(); i++) {
                if (have[i].PermissionSetId == studentId) { haveStudent.add(String.valueOf(have[i].AssigneeId)); }
                if (have[i].PermissionSetId == applicantId) { removeApplicant.add(have[i]); }
            }
            List<PermissionSetAssignment> add = new List<PermissionSetAssignment>();
            for (Integer i = 0; i < users.size(); i++) {
                if (!haveStudent.contains(String.valueOf(users[i].Id))) {
                    add.add(new PermissionSetAssignment(AssigneeId = users[i].Id, PermissionSetId = studentId));
                }
            }
            if (!add.isEmpty()) { insert add; }
            if (!removeApplicant.isEmpty()) { delete removeApplicant; }
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'PortalRoleGrant failed: ' + e.getMessage());
        }
    }
}