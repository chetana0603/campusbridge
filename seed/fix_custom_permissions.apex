// The review/allocate/offer flows check custom permissions that no permission set grants.
// This reports every CampusBridge custom permission, grants the missing ones, and lists who gets them.
Map<String, Id> cp = new Map<String, Id>();
for (CustomPermission c : [SELECT Id, DeveloperName FROM CustomPermission]) { cp.put(c.DeveloperName, c.Id); }
System.debug('DIAG|custom permissions in org: ' + cp.keySet());

Map<String, Id> ps = new Map<String, Id>();
Map<Id, String> psName = new Map<Id, String>();
for (PermissionSet p : [SELECT Id, Name FROM PermissionSet WHERE Name LIKE 'CB%']) { ps.put(p.Name, p.Id); psName.put(p.Id, p.Name); }

// who grants what today
Map<String, Set<String>> granted = new Map<String, Set<String>>();
for (String k : cp.keySet()) { granted.put(k, new Set<String>()); }
Map<Id, String> nameById = new Map<Id, String>();
for (String k : cp.keySet()) { nameById.put(cp.get(k), k); }
Set<String> existingPairs = new Set<String>();
for (SetupEntityAccess sea : [SELECT ParentId, SetupEntityId FROM SetupEntityAccess
        WHERE SetupEntityType = 'CustomPermission' AND SetupEntityId IN :cp.values()]) {
    String perm = nameById.get(sea.SetupEntityId);
    existingPairs.add(sea.ParentId + '|' + sea.SetupEntityId);
    if (perm != null && psName.containsKey(sea.ParentId)) { granted.get(perm).add(psName.get(sea.ParentId)); }
}
for (String k : granted.keySet()) { System.debug('DIAG|' + k + ' granted by: ' + (granted.get(k).isEmpty() ? '(nobody)' : String.join(new List<String>(granted.get(k)), ','))); }

// who should grant what
Map<String, List<String>> want = new Map<String, List<String>>{
    'CB_Review_Application'    => new List<String>{'CB_Admissions', 'CB_Registrar', 'CB_Admin_Bypass'},
    'CB_Run_Allocation'        => new List<String>{'CB_Admissions', 'CB_Registrar', 'CB_Admin_Bypass'},
    'CB_Record_Offer_Response' => new List<String>{'CB_Admissions', 'CB_Registrar', 'CB_Admin_Bypass'},
    'CB_Bypass_Event_Status'   => new List<String>{'CB_Admin_Bypass', 'CB_Event_Coordinator'}
};
List<SetupEntityAccess> add = new List<SetupEntityAccess>();
for (String perm : want.keySet()) {
    if (!cp.containsKey(perm)) { System.debug('FIX|no such custom permission: ' + perm); continue; }
    for (String setName : want.get(perm)) {
        if (!ps.containsKey(setName)) { continue; }
        String pair = ps.get(setName) + '|' + cp.get(perm);
        if (existingPairs.contains(pair)) { continue; }
        add.add(new SetupEntityAccess(ParentId = ps.get(setName), SetupEntityId = cp.get(perm)));
        System.debug('FIX|' + setName + ' += ' + perm);
    }
}
Integer ok = 0;
if (!add.isEmpty()) {
    List<Database.SaveResult> rs = Database.insert(add, false);
    for (Integer i = 0; i < rs.size(); i++) { if (rs[i].isSuccess()) ok++; else System.debug('FIX|FAILED: ' + rs[i].getErrors()[0].getMessage()); }
}
System.debug('FIX|granted ' + ok + ' custom permission(s)');

// who can review now
Set<Id> reviewSets = new Set<Id>();
for (SetupEntityAccess sea : [SELECT ParentId FROM SetupEntityAccess
        WHERE SetupEntityType = 'CustomPermission' AND SetupEntityId = :cp.get('CB_Review_Application')]) { reviewSets.add(sea.ParentId); }
Set<String> canReview = new Set<String>();
for (PermissionSetAssignment a : [SELECT Assignee.Username FROM PermissionSetAssignment
        WHERE PermissionSetId IN :reviewSets AND Assignee.IsActive = true]) { canReview.add(a.Assignee.Username); }
System.debug('DIAG|can review applications now: ' + canReview);
