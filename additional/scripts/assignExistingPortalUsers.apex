List<Id> ids = new List<Id>();

for (User u : [
    SELECT Id
    FROM User
    WHERE Profile.Name = 'CB Portal User'
    AND ContactId != null
    AND IsActive = true
]) {
    ids.add(u.Id);
}

if (!ids.isEmpty()) {
    Id jobId = System.enqueueJob(
        new CBAssignPortalPermissions(ids)
    );
    System.debug('Assignment job queued: ' + jobId);
}
