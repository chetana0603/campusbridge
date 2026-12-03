public without sharing class CBAssignPortalPermissions implements Queueable {

    private List<Id> userIds;

    public CBAssignPortalPermissions(List<Id> ids) {
        userIds = ids;
    }

    public void execute(QueueableContext context) {

        List<PermissionSet> permissionSets = [
            SELECT Id FROM PermissionSet
            WHERE Name = 'CB_Person_Details'
            AND IsOwnedByProfile = false
            LIMIT 1
        ];

        if (permissionSets.isEmpty()) {
            System.debug(LoggingLevel.ERROR,
                'CB_Person_Details permission set is missing');
            return;
        }

        Id psId = permissionSets[0].Id;

        List<User> portalUsers = [
            SELECT Id, ContactId, Contact.AccountId, Profile.Name
            FROM User
            WHERE Id IN :userIds
            AND IsActive = true
            AND ContactId != null
        ];

        Set<Id> eligibleIds = new Set<Id>();
        Map<Id, Id> accountByUser = new Map<Id, Id>();
        Set<Id> accountIds = new Set<Id>();

        for (User u : portalUsers) {
            if (u.Profile.Name != 'CB Portal User') continue;

            eligibleIds.add(u.Id);

            if (u.Contact.AccountId != null) {
                accountByUser.put(u.Id, u.Contact.AccountId);
                accountIds.add(u.Contact.AccountId);
            }
        }

        if (eligibleIds.isEmpty()) return;

        // Existing permission assignments
        Set<Id> assigned = new Set<Id>();

        for (PermissionSetAssignment psa : [
            SELECT AssigneeId
            FROM PermissionSetAssignment
            WHERE PermissionSetId = :psId
            AND AssigneeId IN :eligibleIds
        ]) {
            assigned.add(psa.AssigneeId);
        }

        List<PermissionSetAssignment> newAssignments =
            new List<PermissionSetAssignment>();

        for (Id uid : eligibleIds) {
            if (!assigned.contains(uid)) {
                newAssignments.add(
                    new PermissionSetAssignment(
                        AssigneeId = uid,
                        PermissionSetId = psId
                    )
                );
            }
        }

        if (!newAssignments.isEmpty()) {
            Database.SaveResult[] results =
                Database.insert(newAssignments, false);

            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    System.debug(LoggingLevel.ERROR,
                        'Permission assignment failed for ' +
                        newAssignments[i].AssigneeId + ': ' +
                        results[i].getErrors()[0].getMessage());
                }
            }
        }

        // Run sharing in a separate transaction.
        if (!accountIds.isEmpty()) {
            System.enqueueJob(
                new CBAssignPortalAccountAccess(
                    new List<Id>(eligibleIds)
                )
            );
        }
    }
}