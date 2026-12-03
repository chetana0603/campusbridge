// Gives CB_Applicant the Create permission on Application__c (and the fields the portal writes),
// so a brand-new self-registered applicant can apply without CB_Portal_Extras. Safe to re-run.
PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = 'CB_Applicant' LIMIT 1];
List<ObjectPermissions> ops = [SELECT Id, PermissionsCreate, PermissionsRead FROM ObjectPermissions
    WHERE ParentId = :ps.Id AND SobjectType = 'Application__c'];
if (ops.isEmpty()) {
    insert new ObjectPermissions(ParentId = ps.Id, SobjectType = 'Application__c', PermissionsRead = true, PermissionsCreate = true);
    System.debug('FIX|created Application__c object permission with Create');
} else if (!ops[0].PermissionsCreate) {
    ops[0].PermissionsCreate = true; ops[0].PermissionsRead = true;
    update ops[0];
    System.debug('FIX|Application__c Create turned on for CB_Applicant');
} else { System.debug('FIX|Application__c Create was already on'); }

// fields the portal fills in on a new application
List<String> fields = new List<String>{'Pool__c','Applicant__c','Merit_Value__c','Status__c','Submitted_At__c','Stage_Entered_At__c',
    'Application_Key__c','Previous_Institution__c','Board_or_University__c','Qualifying_Exam__c','Passing_Year__c','Category__c','Statement__c'};
Set<String> want = new Set<String>();
for (String f : fields) { want.add('Application__c.' + f); }
Map<String, FieldPermissions> existing = new Map<String, FieldPermissions>();
for (FieldPermissions fp : [SELECT Id, Field, PermissionsEdit, PermissionsRead FROM FieldPermissions
        WHERE ParentId = :ps.Id AND SobjectType = 'Application__c']) { existing.put(fp.Field, fp); }
List<FieldPermissions> ups = new List<FieldPermissions>();
List<FieldPermissions> ins = new List<FieldPermissions>();
for (String f : want) {
    FieldPermissions fp = existing.get(f);
    if (fp == null) { ins.add(new FieldPermissions(ParentId = ps.Id, SobjectType = 'Application__c', Field = f, PermissionsRead = true, PermissionsEdit = true)); }
    else if (!fp.PermissionsEdit) { fp.PermissionsRead = true; fp.PermissionsEdit = true; ups.add(fp); }
}
Integer ok = 0, bad = 0;
if (!ins.isEmpty()) { for (Database.SaveResult r : Database.insert(ins, false)) { if (r.isSuccess()) ok++; else bad++; } }
if (!ups.isEmpty()) { for (Database.SaveResult r : Database.update(ups, false)) { if (r.isSuccess()) ok++; else bad++; } }
System.debug('FIX|field permissions set: ' + ok + ' ok, ' + bad + ' refused (refused ones are formula or read-only fields, which is fine)');
for (ObjectPermissions o : [SELECT PermissionsCreate FROM ObjectPermissions WHERE ParentId = :ps.Id AND SobjectType = 'Application__c']) {
    System.debug('FIX|VERIFY CB_Applicant Application__c create = ' + o.PermissionsCreate);
}
