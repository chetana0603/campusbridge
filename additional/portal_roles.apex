// Gives the demo portal users the right roles: students get CB_Student, no CB_Applicant, plus the portal extras.
Map<String, Id> ps = new Map<String, Id>();
List<PermissionSet> sets = [SELECT Id, Name FROM PermissionSet WHERE Name IN ('CB_Student', 'CB_Applicant', 'CB_Portal_Extras', 'CB_Person_Details')];
for (Integer i = 0; i < sets.size(); i++) { ps.put(sets[i].Name, sets[i].Id); }
System.debug('SETS FOUND: ' + ps.keySet());

List<String> students = new List<String>{'cb.aditi.rao', 'cb.bhavna.iyer', 'cb.charan.reddy', 'cb.ananya.applicant'};
List<String> applicants = new List<String>{'cb.rohan.applicant'};
List<User> users = new List<User>();
for (String p : students) { users.addAll([SELECT Id, Username FROM User WHERE Username LIKE :(p + '%') AND IsActive = true]); }
Set<Id> studentIds = new Set<Id>();
for (Integer i = 0; i < users.size(); i++) { studentIds.add(users[i].Id); }
for (String p : applicants) { users.addAll([SELECT Id, Username FROM User WHERE Username LIKE :(p + '%') AND IsActive = true]); }

Set<Id> userIds = new Set<Id>();
for (Integer i = 0; i < users.size(); i++) { userIds.add(users[i].Id); }
List<PermissionSetAssignment> have = [SELECT Id, AssigneeId, PermissionSetId FROM PermissionSetAssignment WHERE AssigneeId IN :userIds];
Set<String> haveKey = new Set<String>();
List<PermissionSetAssignment> removeApplicant = new List<PermissionSetAssignment>();
for (Integer i = 0; i < have.size(); i++) {
    haveKey.add(String.valueOf(have[i].AssigneeId) + '|' + String.valueOf(have[i].PermissionSetId));
    if (studentIds.contains(have[i].AssigneeId) && have[i].PermissionSetId == ps.get('CB_Applicant')) { removeApplicant.add(have[i]); }
}
List<PermissionSetAssignment> add = new List<PermissionSetAssignment>();
for (Integer i = 0; i < users.size(); i++) {
    List<String> want = new List<String>{'CB_Portal_Extras', 'CB_Person_Details'};
    if (studentIds.contains(users[i].Id)) { want.add('CB_Student'); }
    for (Integer j = 0; j < want.size(); j++) {
        Id sid = ps.get(want[j]);
        if (sid != null && !haveKey.contains(String.valueOf(users[i].Id) + '|' + String.valueOf(sid))) {
            add.add(new PermissionSetAssignment(AssigneeId = users[i].Id, PermissionSetId = sid));
        }
    }
}
for (Integer i = 0; i < users.size(); i++) { System.debug('USER: ' + users[i].Username + (studentIds.contains(users[i].Id) ? ' (student)' : ' (applicant)')); }
Database.SaveResult[] res = Database.insert(add, false);
for (Integer i = 0; i < res.size(); i++) {
    System.debug('ADD ' + add[i].AssigneeId + ' / ' + add[i].PermissionSetId + ' -> ' + (res[i].isSuccess() ? 'OK' : res[i].getErrors()[0].getMessage()));
}
if (!removeApplicant.isEmpty()) { delete removeApplicant; System.debug('REMOVED CB_Applicant from ' + removeApplicant.size() + ' student assignment(s)'); }
System.debug('DONE');
