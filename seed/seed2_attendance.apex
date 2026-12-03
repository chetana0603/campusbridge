// SEED 2: attendance for the demo offerings (8 past classes each). Re-run until it prints ALL DONE.
Integer sessions = 8;
List<Course_Offering__c> offs = [SELECT Id, Course__r.Name FROM Course_Offering__c WHERE Offering_Key__c LIKE 'DEMO|%' ORDER BY Course__r.Name];
List<Date> days = new List<Date>();
Integer back = 2;
while (days.size() < sessions) {
    Date d = Date.today().addDays(-back); back++;
    String dow = Datetime.newInstance(d, Time.newInstance(0, 0, 0, 0)).format('E');
    if (dow != 'Sat' && dow != 'Sun') { days.add(d); }
}
Boolean ranOut = false;
for (Integer oi = 0; oi < offs.size() && !ranOut; oi++) {
    Map<Id, String> nameByReg = new Map<Id, String>();
    for (Course_Registration__c r : [SELECT Id, Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name FROM Course_Registration__c WHERE Offering__c = :offs[oi].Id]) {
        nameByReg.put(r.Id, r.Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name);
    }
    for (Integer si = 0; si < sessions; si++) {
        if (Limits.getQueries() > 60) { ranOut = true; break; }
        List<Id> absent = new List<Id>();
        for (Id rid : nameByReg.keySet()) {
            String nm = nameByReg.get(rid);
            if (nm == 'Charan Reddy' && (si == 0 || si == 2 || si == 5 || si == 6)) absent.add(rid);
            if (nm == 'Bhavna Iyer' && (si == 3 || si == 7)) absent.add(rid);
            if (nm == 'Aditi Rao' && si == 4 && oi == 1) absent.add(rid);
        }
        try { SlotAttendanceService.takeBySlot(offs[oi].Id, days[si], Math.mod(si, 2) + 1, absent); }
        catch (Exception e) { System.debug('SEED|skip ' + offs[oi].Course__r.Name + ' day ' + si + ': ' + e.getMessage()); }
    }
}
if (ranOut) { System.debug('SEED|RUN AGAIN: hit the query budget, run seed2 once more'); return; }
// hand the classes to the faculty user (if one exists) so Faculty can see them
List<PermissionSetAssignment> fac = [SELECT AssigneeId FROM PermissionSetAssignment WHERE PermissionSet.Name LIKE '%Faculty%' AND Assignee.IsActive = true AND AssigneeId != :UserInfo.getUserId() LIMIT 1];
if (!fac.isEmpty()) {
    for (Course_Offering__c o : offs) { o.Instructor__c = fac[0].AssigneeId; }
    update offs;
    System.debug('SEED|offerings handed to faculty user ' + fac[0].AssigneeId);
} else { System.debug('SEED|no separate Faculty user found: offerings stay with you'); }
System.debug('SEED|ALL DONE seed2. Next: seed3_results.apex');
