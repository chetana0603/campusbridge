// Prints the real reason an object/field permission change is refused.
PermissionSet p = [SELECT Id, Name, IsOwnedByProfile, LicenseId, License.Name, NamespacePrefix
    FROM PermissionSet WHERE Name = 'CB_Admissions' LIMIT 1];
System.debug('WHY|set=' + p.Name + ' ownedByProfile=' + p.IsOwnedByProfile + ' license=' + p.License.Name + ' ns=' + p.NamespacePrefix);

List<ObjectPermissions> cur = [SELECT Id, PermissionsRead, PermissionsCreate, PermissionsEdit, PermissionsDelete
    FROM ObjectPermissions WHERE ParentId = :p.Id AND SobjectType = 'Notification_Work__c'];
System.debug('WHY|existing Notification_Work__c rows for CB_Admissions: ' + cur.size());
if (!cur.isEmpty()) { System.debug('WHY|current read=' + cur[0].PermissionsRead + ' create=' + cur[0].PermissionsCreate + ' edit=' + cur[0].PermissionsEdit); }

if (cur.isEmpty()) {
    ObjectPermissions o = new ObjectPermissions(ParentId = p.Id, SobjectType = 'Notification_Work__c',
        PermissionsRead = true, PermissionsCreate = true, PermissionsEdit = true);
    Database.SaveResult r = Database.insert(o, false);
    System.debug('WHY|INSERT success=' + r.isSuccess() + (r.isSuccess() ? '' : ' :: ' + r.getErrors()[0].getStatusCode() + ' ' + r.getErrors()[0].getMessage()));
} else {
    ObjectPermissions o = cur[0];
    o.PermissionsRead = true; o.PermissionsCreate = true; o.PermissionsEdit = true;
    Database.SaveResult r = Database.update(o, false);
    System.debug('WHY|UPDATE success=' + r.isSuccess() + (r.isSuccess() ? '' : ' :: ' + r.getErrors()[0].getStatusCode() + ' ' + r.getErrors()[0].getMessage()));
}

// who is the Admissions Tester and what do they hold?
for (User u : [SELECT Id, Username, Profile.Name FROM User WHERE Username LIKE 'chetanav@%' OR Name LIKE '%Admissions Tester%']) {
    List<String> sets = new List<String>();
    for (PermissionSetAssignment a : [SELECT PermissionSet.Name FROM PermissionSetAssignment WHERE AssigneeId = :u.Id]) { sets.add(a.PermissionSet.Name); }
    System.debug('WHY|user ' + u.Username + ' profile=' + u.Profile.Name + ' sets=' + String.join(sets, ','));
    // can that user's sets see the outbox?
    Set<Id> ids = new Set<Id>();
    for (PermissionSetAssignment a : [SELECT PermissionSetId FROM PermissionSetAssignment WHERE AssigneeId = :u.Id]) { ids.add(a.PermissionSetId); }
    for (ObjectPermissions o : [SELECT Parent.Name, PermissionsRead, PermissionsCreate FROM ObjectPermissions
            WHERE ParentId IN :ids AND SobjectType = 'Notification_Work__c']) {
        System.debug('WHY|   ' + o.Parent.Name + ' notification read=' + o.PermissionsRead + ' create=' + o.PermissionsCreate);
    }
}
