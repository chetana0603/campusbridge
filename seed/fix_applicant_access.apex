// Diagnoses AND fixes portal access. Run as admin. Read lines starting DIAG| and FIX|
// Rule: a Contact with a Program Enrollment is a STUDENT, anyone else is an APPLICANT.
Map<String, Id> ps = new Map<String, Id>();
for (PermissionSet p : [SELECT Id, Name FROM PermissionSet WHERE Name LIKE 'CB%']) { ps.put(p.Name, p.Id); }
System.debug('DIAG|permission sets in org: ' + ps.keySet());

List<User> portal = [SELECT Id, Username, ContactId, Profile.Name FROM User WHERE ContactId != null AND IsActive = true ORDER BY Username];
Set<Id> contactIds = new Set<Id>();
for (User u : portal) { contactIds.add(u.ContactId); }
Set<Id> enrolled = new Set<Id>();
for (Program_Enrollment__c pe : [SELECT Student__c FROM Program_Enrollment__c WHERE Student__c IN :contactIds]) { enrolled.add(pe.Student__c); }

// what each user currently holds
Map<Id, Set<String>> held = new Map<Id, Set<String>>();
Map<Id, Set<Id>> heldIds = new Map<Id, Set<Id>>();
for (User u : portal) { held.put(u.Id, new Set<String>()); heldIds.put(u.Id, new Set<Id>()); }
for (PermissionSetAssignment a : [SELECT AssigneeId, PermissionSetId, PermissionSet.Name FROM PermissionSetAssignment WHERE AssigneeId IN :portal]) {
    if (held.containsKey(a.AssigneeId)) { held.get(a.AssigneeId).add(a.PermissionSet.Name); heldIds.get(a.AssigneeId).add(a.PermissionSetId); }
}

// which of those sets actually grant Create on Application__c
Set<Id> allSetIds = new Set<Id>();
for (Set<Id> s : heldIds.values()) { allSetIds.addAll(s); }
Set<Id> grantsAppCreate = new Set<Id>();
for (ObjectPermissions op : [SELECT ParentId FROM ObjectPermissions WHERE SobjectType = 'Application__c' AND PermissionsCreate = true AND ParentId IN :allSetIds]) {
    grantsAppCreate.add(op.ParentId);
}

for (User u : portal) {
    Boolean isStudent = enrolled.contains(u.ContactId);
    Boolean canCreate = false;
    for (Id sid : heldIds.get(u.Id)) { if (grantsAppCreate.contains(sid)) { canCreate = true; break; } }
    System.debug('DIAG|' + u.Username + ' | ' + (isStudent ? 'STUDENT' : 'APPLICANT') + ' | canCreateApplication=' + canCreate
        + ' | sets=' + String.join(new List<String>(held.get(u.Id)), ','));
}

// ---- fix ----
List<String> applicantSets = new List<String>{'CB_Applicant', 'CB_Portal_Extras', 'CB_Person_Details', 'CB_Portal_Home'};
List<String> studentSets   = new List<String>{'CB_Student', 'CB_Portal_Extras', 'CB_Person_Details', 'CB_Portal_Home', 'CB_Portal_Term'};
List<PermissionSetAssignment> add = new List<PermissionSetAssignment>();
List<Id> removeIds = new List<Id>();
Map<Id, Id> psaByUserSet = new Map<Id, Id>();
for (PermissionSetAssignment a : [SELECT Id, AssigneeId, PermissionSet.Name FROM PermissionSetAssignment WHERE AssigneeId IN :portal AND PermissionSet.Name = 'CB_Applicant']) {
    psaByUserSet.put(a.AssigneeId, a.Id);
}
for (User u : portal) {
    Boolean isStudent = enrolled.contains(u.ContactId);
    for (String want : (isStudent ? studentSets : applicantSets)) {
        if (ps.containsKey(want) && !held.get(u.Id).contains(want)) {
            add.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.get(want)));
            System.debug('FIX|' + u.Username + ' += ' + want);
        }
    }
    if (isStudent && psaByUserSet.containsKey(u.Id)) { removeIds.add(psaByUserSet.get(u.Id)); System.debug('FIX|' + u.Username + ' -= CB_Applicant (is a student)'); }
}
if (!add.isEmpty()) {
    List<Database.SaveResult> rs = Database.insert(add, false);
    for (Integer i = 0; i < rs.size(); i++) { if (!rs[i].isSuccess()) System.debug('FIX|FAILED ' + add[i].AssigneeId + ': ' + rs[i].getErrors()[0].getMessage()); }
}
if (!removeIds.isEmpty()) { delete [SELECT Id FROM PermissionSetAssignment WHERE Id IN :removeIds]; }
System.debug('FIX|added ' + add.size() + ' assignment(s), removed ' + removeIds.size());

// ---- is there anything to apply to? ----
Datetime now = System.now();
Integer openPools = 0;
for (Admission_Pool__c p : [SELECT Program_Intake__r.Intake_Code__c, Program_Intake__r.Status__c, Program_Intake__r.Applications_Open__c,
        Program_Intake__r.Applications_Close__c, Capacity__c, Minimum_Eligible__c, Maximum_Eligible__c FROM Admission_Pool__c]) {
    Boolean acceptingNow = p.Program_Intake__r.Status__c == 'Open'
        && (p.Program_Intake__r.Applications_Open__c == null || p.Program_Intake__r.Applications_Open__c <= now)
        && (p.Program_Intake__r.Applications_Close__c == null || p.Program_Intake__r.Applications_Close__c > now);
    if (acceptingNow) { openPools++; }
    System.debug('DIAG|pool ' + p.Program_Intake__r.Intake_Code__c + ' status=' + p.Program_Intake__r.Status__c
        + ' acceptingNow=' + acceptingNow + ' cap=' + p.Capacity__c + ' merit ' + p.Minimum_Eligible__c + '-' + p.Maximum_Eligible__c);
}
System.debug('DIAG|pools accepting applications right now: ' + openPools);
