// Gives every active portal user (anyone with a Contact) the CB_Portal_Home permission set.
// Also reports who is an applicant and who is a student. Safe to re-run.
List<PermissionSet> sets = [SELECT Id FROM PermissionSet WHERE Name = 'CB_Portal_Home' LIMIT 1];
if (sets.isEmpty()) { System.debug('SEED|STOP deploy CB_Portal_Home first'); return; }
Id psId = sets[0].Id;
Set<Id> have = new Set<Id>();
for (PermissionSetAssignment a : [SELECT AssigneeId FROM PermissionSetAssignment WHERE PermissionSetId = :psId]) { have.add(a.AssigneeId); }
List<User> portal = [SELECT Id, Username, ContactId FROM User WHERE ContactId != null AND IsActive = true];
List<PermissionSetAssignment> add = new List<PermissionSetAssignment>();
Set<Id> contactIds = new Set<Id>();
for (User u : portal) { contactIds.add(u.ContactId); if (!have.contains(u.Id)) { add.add(new PermissionSetAssignment(PermissionSetId = psId, AssigneeId = u.Id)); } }
if (!add.isEmpty()) {
    List<Database.SaveResult> rs = Database.insert(add, false);
    for (Integer i = 0; i < rs.size(); i++) { if (!rs[i].isSuccess()) System.debug('SEED|assign failed ' + add[i].AssigneeId + ': ' + rs[i].getErrors()[0].getMessage()); }
}
System.debug('SEED|CB_Portal_Home assigned to ' + add.size() + ' more user(s)');
Set<Id> enrolled = new Set<Id>();
for (Program_Enrollment__c pe : [SELECT Student__c FROM Program_Enrollment__c WHERE Student__c IN :contactIds]) { enrolled.add(pe.Student__c); }
for (User u : portal) { System.debug('SEED|' + u.Username + ' -> ' + (enrolled.contains(u.ContactId) ? 'STUDENT view' : 'APPLICANT view')); }
