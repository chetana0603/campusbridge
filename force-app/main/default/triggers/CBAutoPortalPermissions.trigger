trigger CBAutoPortalPermissions on User (after insert, after update) {

    Set<Id> userIds = new Set<Id>();

    for (User u : Trigger.new) {
        if (!u.IsActive || u.ContactId == null) {
            continue;
        }

        if (Trigger.isInsert) {
            userIds.add(u.Id);
        } else {
            User oldUser = Trigger.oldMap.get(u.Id);

            if (u.ContactId != oldUser.ContactId ||
                u.ProfileId != oldUser.ProfileId ||
                u.IsActive != oldUser.IsActive) {
                userIds.add(u.Id);
            }
        }
    }

    if (!userIds.isEmpty()) {
        System.enqueueJob(
            new CBAssignPortalPermissions(new List<Id>(userIds))
        );
    }
}