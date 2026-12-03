// "No such column 'Email' on entity 'Contact'" means the running user has no field-level read.
// This grants every staff persona read on all permissionable Contact fields, plus edit where the
// services write back. Re-runnable. Read FIX| lines.
List<String> staffSets = new List<String>{'CB_Admissions','CB_Registrar','CB_Finance','CB_Exam_Controller',
    'CB_Event_Coordinator','CB_HOD','CB_Faculty','CB_Dean','CB_Support'};
List<String> editable = new List<String>{'Email','Phone','Birthdate','Gender__c','Nationality__c',
    'Guardian_Name__c','Guardian_Phone__c','Personal_registration_no__c','FirstName'};
Set<String> editSet = new Set<String>(editable);

Map<String, Id> ps = new Map<String, Id>();
for (PermissionSet p : [SELECT Id, Name FROM PermissionSet WHERE Name IN :staffSets]) { ps.put(p.Name, p.Id); }
System.debug('FIX|permission sets found: ' + ps.keySet());

// every Contact field that can carry a permission
List<String> fieldNames = new List<String>();
for (Schema.SObjectField f : Contact.SObjectType.getDescribe().fields.getMap().values()) {
    Schema.DescribeFieldResult d = f.getDescribe();
    if (d.isPermissionable()) { fieldNames.add(d.getName()); }
}
System.debug('FIX|permissionable Contact fields: ' + fieldNames.size());

// make sure the object itself is readable first
List<ObjectPermissions> opUp = new List<ObjectPermissions>();
List<ObjectPermissions> opIn = new List<ObjectPermissions>();
Set<Id> haveObj = new Set<Id>();
for (ObjectPermissions o : [SELECT Id, ParentId, PermissionsRead FROM ObjectPermissions
        WHERE SobjectType = 'Contact' AND ParentId IN :ps.values()]) {
    haveObj.add(o.ParentId);
    if (!o.PermissionsRead) { o.PermissionsRead = true; opUp.add(o); }
}
for (Id pid : ps.values()) {
    if (!haveObj.contains(pid)) { opIn.add(new ObjectPermissions(ParentId = pid, SobjectType = 'Contact', PermissionsRead = true)); }
}
if (!opIn.isEmpty()) { Database.insert(opIn, false); }
if (!opUp.isEmpty()) { Database.update(opUp, false); }
System.debug('FIX|Contact object read: ' + opIn.size() + ' added, ' + opUp.size() + ' turned on');

// field permissions
Map<String, FieldPermissions> have = new Map<String, FieldPermissions>();
for (FieldPermissions fp : [SELECT Id, ParentId, Field, PermissionsRead, PermissionsEdit FROM FieldPermissions
        WHERE SobjectType = 'Contact' AND ParentId IN :ps.values()]) {
    have.put(fp.ParentId + '|' + fp.Field, fp);
}
List<FieldPermissions> ins = new List<FieldPermissions>();
List<FieldPermissions> ups = new List<FieldPermissions>();
for (Id pid : ps.values()) {
    for (String fn : fieldNames) {
        String api = 'Contact.' + fn;
        Boolean wantEdit = editSet.contains(fn);
        FieldPermissions fp = have.get(pid + '|' + api);
        if (fp == null) {
            ins.add(new FieldPermissions(ParentId = pid, SobjectType = 'Contact', Field = api, PermissionsRead = true, PermissionsEdit = wantEdit));
        } else if (!fp.PermissionsRead || (wantEdit && !fp.PermissionsEdit)) {
            fp.PermissionsRead = true;
            if (wantEdit) { fp.PermissionsEdit = true; }
            ups.add(fp);
        }
    }
}
Integer ok = 0, refused = 0;
if (!ins.isEmpty()) { for (Database.SaveResult r : Database.insert(ins, false)) { if (r.isSuccess()) ok++; else refused++; } }
if (!ups.isEmpty()) { for (Database.SaveResult r : Database.update(ups, false)) { if (r.isSuccess()) ok++; else refused++; } }
System.debug('FIX|Contact field permissions: ' + ok + ' set, ' + refused + ' refused (read-only or system fields, which is expected)');

// verify the field that broke Allocate Seats
for (FieldPermissions fp : [SELECT Parent.Name, PermissionsRead FROM FieldPermissions
        WHERE SobjectType = 'Contact' AND Field = 'Contact.Email' AND ParentId IN :ps.values()]) {
    System.debug('FIX|VERIFY ' + fp.Parent.Name + ' can read Contact.Email = ' + fp.PermissionsRead);
}
