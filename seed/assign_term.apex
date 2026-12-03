// Gives every active portal user who already holds CB_Portal_Extras the CB_Portal_Term permission set.
PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'CB_Portal_Term' LIMIT 1];
Set<Id> have = new Set<Id>();
for (PermissionSetAssignment a : [SELECT AssigneeId FROM PermissionSetAssignment WHERE PermissionSetId = :ps.Id]) { have.add(a.AssigneeId); }
List<PermissionSetAssignment> add = new List<PermissionSetAssignment>();
for (PermissionSetAssignment a : [SELECT AssigneeId FROM PermissionSetAssignment WHERE PermissionSet.Name = 'CB_Portal_Extras' AND Assignee.IsActive = true]) {
    if (!have.contains(a.AssigneeId)) { add.add(new PermissionSetAssignment(PermissionSetId = ps.Id, AssigneeId = a.AssigneeId)); have.add(a.AssigneeId); }
}
insert add;
System.debug('SEED|CB_Portal_Term assigned to ' + add.size() + ' users');
