// Grants every staff persona READ on all CampusBridge objects and fields, plus CREATE/EDIT on the
// objects that persona's services actually write. Stops the endless "not supported" / "no such column"
// errors. Re-runnable: prints RUN AGAIN if it hits the DML ceiling, just run it again.
Map<String, Set<String>> writeFor = new Map<String, Set<String>>{
 'CB_Admissions' => new Set<String>{'Application__c','Admission_Offer__c','Admission_Pool__c','Notification_Work__c','Contact','Student_Charge__c','Program_Enrollment__c','Identifier_Sequence__c'},
 'CB_Registrar' => new Set<String>{'Application__c','Admission_Offer__c','Program_Enrollment__c','Semester_Enrollment__c','Course_Registration__c','Class_Session__c','Attendance_Record__c','Exam_Registration__c','Identifier_Sequence__c','Notification_Work__c','Contact','Program_Change_Request__c'},
 'CB_Finance' => new Set<String>{'Payment__c','Payment_Allocation__c','Student_Charge__c','Fee_Schedule__c','Scholarship_Award__c','Scholarship_Run__c','Notification_Work__c','Program_Enrollment__c','Contact','Identifier_Sequence__c','Admission_Offer__c','Application__c','Semester_Enrollment__c'},
 'CB_Exam_Controller' => new Set<String>{'Exam_Sitting__c','Exam_Registration__c','Result_Attempt__c','Coursework_Mark__c','Course_Registration__c','Semester_Enrollment__c','Program_Enrollment__c','Notification_Work__c','Student_Charge__c'},
 'CB_Faculty' => new Set<String>{'Class_Session__c','Attendance_Record__c','Coursework_Mark__c','Course_Offering__c','Notification_Work__c','Result_Attempt__c'},
 'CB_HOD' => new Set<String>{'Course_Offering__c','Staff_Assignment__c','Program_Change_Request__c','Curriculum_Item__c','Notification_Work__c','Class_Session__c'},
 'CB_Event_Coordinator' => new Set<String>{'University_Event__c','Event_Registration__c','Student_Charge__c','Notification_Work__c'},
 'CB_Dean' => new Set<String>{'University_Event__c','Notification_Work__c'},
 'CB_Support' => new Set<String>{'Notification_Work__c'}
};
Map<String, Id> ps = new Map<String, Id>();
for (PermissionSet p : [SELECT Id, Name FROM PermissionSet WHERE Name IN :writeFor.keySet()]) { ps.put(p.Name, p.Id); }

// every CampusBridge object (custom objects, not metadata types)
List<String> objs = new List<String>();
for (Schema.SObjectType t : Schema.getGlobalDescribe().values()) {
    Schema.DescribeSObjectResult d = t.getDescribe();
    String n = d.getName();
    if (!n.endsWith('__c') || n.contains('__mdt') || n.contains('__History') || n.contains('__Share')) { continue; }
    if (!d.isCustom() || !d.isAccessible() || !d.isCreateable()) { continue; }
    objs.add(n);
}
objs.add('Contact');
System.debug('FIX|objects=' + objs.size() + ' sets=' + ps.size());

// --- object permissions ---
Map<String, ObjectPermissions> haveObj = new Map<String, ObjectPermissions>();
for (ObjectPermissions o : [SELECT Id, ParentId, SobjectType, PermissionsRead, PermissionsCreate, PermissionsEdit
        FROM ObjectPermissions WHERE ParentId IN :ps.values() AND SobjectType IN :objs]) {
    haveObj.put(o.ParentId + '|' + o.SobjectType, o);
}
List<ObjectPermissions> oIns = new List<ObjectPermissions>();
List<ObjectPermissions> oUps = new List<ObjectPermissions>();
for (String setName : ps.keySet()) {
    Id pid = ps.get(setName);
    Set<String> w = writeFor.get(setName);
    for (String o : objs) {
        Boolean wantWrite = w.contains(o);
        ObjectPermissions cur = haveObj.get(pid + '|' + o);
        if (cur == null) {
            oIns.add(new ObjectPermissions(ParentId = pid, SobjectType = o, PermissionsRead = true,
                PermissionsCreate = wantWrite, PermissionsEdit = wantWrite));
        } else if (!cur.PermissionsRead || (wantWrite && (!cur.PermissionsCreate || !cur.PermissionsEdit))) {
            cur.PermissionsRead = true;
            if (wantWrite) { cur.PermissionsCreate = true; cur.PermissionsEdit = true; }
            oUps.add(cur);
        }
    }
}
Integer ook = 0, obad = 0;
if (!oIns.isEmpty()) { for (Database.SaveResult r : Database.insert(oIns, false)) { if (r.isSuccess()) ook++; else obad++; } }
if (!oUps.isEmpty()) { for (Database.SaveResult r : Database.update(oUps, false)) { if (r.isSuccess()) ook++; else obad++; } }
System.debug('FIX|object permissions: ' + ook + ' set, ' + obad + ' refused');

// --- field permissions, one object at a time so we stay inside the limits ---
Integer budget = 8000;
Integer fok = 0, fbad = 0;
Boolean ranOut = false;
for (String o : objs) {
    if (ranOut) { break; }
    List<String> fields = new List<String>();
    for (Schema.SObjectField f : Schema.getGlobalDescribe().get(o).getDescribe().fields.getMap().values()) {
        Schema.DescribeFieldResult d = f.getDescribe();
        if (d.isPermissionable()) { fields.add(o + '.' + d.getName()); }
    }
    if (fields.isEmpty()) { continue; }
    Map<String, FieldPermissions> have = new Map<String, FieldPermissions>();
    for (FieldPermissions fp : [SELECT Id, ParentId, Field, PermissionsRead, PermissionsEdit FROM FieldPermissions
            WHERE SobjectType = :o AND ParentId IN :ps.values()]) {
        have.put(fp.ParentId + '|' + fp.Field, fp);
    }
    List<FieldPermissions> ins = new List<FieldPermissions>();
    List<FieldPermissions> ups = new List<FieldPermissions>();
    for (String setName : ps.keySet()) {
        Id pid = ps.get(setName);
        Boolean wantEdit = writeFor.get(setName).contains(o);
        for (String api : fields) {
            FieldPermissions fp = have.get(pid + '|' + api);
            if (fp == null) { ins.add(new FieldPermissions(ParentId = pid, SobjectType = o, Field = api, PermissionsRead = true, PermissionsEdit = wantEdit)); }
            else if (!fp.PermissionsRead || (wantEdit && !fp.PermissionsEdit)) {
                fp.PermissionsRead = true;
                if (wantEdit) { fp.PermissionsEdit = true; }
                ups.add(fp);
            }
        }
    }
    if (Limits.getDmlRows() + ins.size() + ups.size() > budget) { ranOut = true; System.debug('FIX|stopped at ' + o); break; }
    if (!ins.isEmpty()) { for (Database.SaveResult r : Database.insert(ins, false)) { if (r.isSuccess()) fok++; else fbad++; } }
    if (!ups.isEmpty()) { for (Database.SaveResult r : Database.update(ups, false)) { if (r.isSuccess()) fok++; else fbad++; } }
}
System.debug('FIX|field permissions: ' + fok + ' set, ' + fbad + ' refused (read-only and formula fields refuse edit, which is fine)');
System.debug(ranOut ? 'FIX|RUN AGAIN' : 'FIX|ALL DONE');
