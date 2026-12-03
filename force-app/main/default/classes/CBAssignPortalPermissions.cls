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
        Map<Id, Id> contactByUser = new Map<Id, Id>();

        for (User u : portalUsers) {
            if (u.Profile.Name != 'CB Portal User') continue;

            eligibleIds.add(u.Id);
            contactByUser.put(u.Id, u.ContactId);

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

        // Give the applicant role only to people who have never enrolled.
        // This preserves PortalRoleGrant's applicant-to-student transition.
        Set<Id> enrolledContacts = new Set<Id>();
        Set<Id> applicantContactIds = new Set<Id>();
        applicantContactIds.addAll(contactByUser.values());
        for (Program_Enrollment__c pe : [
            SELECT Student__c FROM Program_Enrollment__c
            WHERE Student__c IN :applicantContactIds
        ]) {
            enrolledContacts.add(pe.Student__c);
        }

        Set<Id> applicantUserIds = new Set<Id>();
        for (Id uid : contactByUser.keySet()) {
            if (!enrolledContacts.contains(contactByUser.get(uid))) {
                applicantUserIds.add(uid);
            }
        }

        if (!applicantUserIds.isEmpty()) {
            List<PermissionSet> applicantSets = [
                SELECT Id FROM PermissionSet
                WHERE Name = 'CB_Applicant' AND IsOwnedByProfile = false
                LIMIT 1
            ];
            if (!applicantSets.isEmpty()) {
                Id applicantPsId = applicantSets[0].Id;
                Set<Id> haveApplicant = new Set<Id>();
                for (PermissionSetAssignment psa : [
                    SELECT AssigneeId FROM PermissionSetAssignment
                    WHERE PermissionSetId = :applicantPsId
                    AND AssigneeId IN :applicantUserIds
                ]) {
                    haveApplicant.add(psa.AssigneeId);
                }
                List<PermissionSetAssignment> applicantAssignments =
                    new List<PermissionSetAssignment>();
                for (Id uid : applicantUserIds) {
                    if (!haveApplicant.contains(uid)) {
                        applicantAssignments.add(new PermissionSetAssignment(
                            AssigneeId = uid, PermissionSetId = applicantPsId
                        ));
                    }
                }
                if (!applicantAssignments.isEmpty()) {
                    Database.SaveResult[] applicantResults =
                        Database.insert(applicantAssignments, false);
                    for (Integer i = 0; i < applicantResults.size(); i++) {
                        if (!applicantResults[i].isSuccess()) {
                            System.debug(LoggingLevel.ERROR,
                                'CB_Applicant grant failed: ' +
                                applicantAssignments[i].AssigneeId + ' ' +
                                applicantResults[i].getErrors()[0].getMessage());
                        }
                    }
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