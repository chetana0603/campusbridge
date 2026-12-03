// SEED 6: attendance for every enrolled student, written directly (no teacher checks, no flow).
// 10 past weekday classes per course section. Safe to re-run: existing sessions are reused.
Integer PER_COURSE = 10;
List<Course_Registration__c> regs = [SELECT Id, Offering__c, Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name
    FROM Course_Registration__c WHERE Offering__c != null LIMIT 2000];
if (regs.isEmpty()) { System.debug('SEED|STOP no course registrations with an offering'); return; }
Map<Id, List<Course_Registration__c>> byOffering = new Map<Id, List<Course_Registration__c>>();
for (Course_Registration__c r : regs) {
    if (!byOffering.containsKey(r.Offering__c)) { byOffering.put(r.Offering__c, new List<Course_Registration__c>()); }
    byOffering.get(r.Offering__c).add(r);
}
System.debug('SEED|offerings=' + byOffering.size() + ' registrations=' + regs.size());

List<Room__c> rooms = [SELECT Id FROM Room__c ORDER BY Capacity__c DESC LIMIT 1];
if (rooms.isEmpty()) { System.debug('SEED|STOP no Room records exist'); return; }
Id roomId = rooms[0].Id;

// past weekdays
List<Datetime> slots = new List<Datetime>();
Integer back = 1;
while (slots.size() < PER_COURSE) {
    Date d = Date.today().addDays(-back); back++;
    String dow = Datetime.newInstance(d, Time.newInstance(0,0,0,0)).format('E');
    if (dow == 'Sat' || dow == 'Sun') { continue; }
    slots.add(Datetime.newInstance(d, Time.newInstance(9 + Math.mod(slots.size(), 3), 0, 0, 0)));
}

Set<String> existingKeys = new Set<String>();
Map<String, Id> sessionByKey = new Map<String, Id>();
for (Class_Session__c c : [SELECT Id, Session_Key__c FROM Class_Session__c WHERE Offering__c IN :byOffering.keySet()]) {
    existingKeys.add(c.Session_Key__c); sessionByKey.put(c.Session_Key__c, c.Id);
}
List<Class_Session__c> newSessions = new List<Class_Session__c>();
for (Id offId : byOffering.keySet()) {
    for (Datetime t : slots) {
        String key = offId + '|' + t.getTime();
        if (existingKeys.contains(key)) { continue; }
        newSessions.add(new Class_Session__c(Offering__c = offId, Room__c = roomId, Starts_At__c = t, Ends_At__c = t.addMinutes(50),
            Status__c = 'Held', Session_Key__c = key));
    }
}
if (!newSessions.isEmpty()) {
    List<Database.SaveResult> rs = Database.insert(newSessions, false);
    Integer bad = 0;
    for (Integer i = 0; i < rs.size(); i++) {
        if (rs[i].isSuccess()) { sessionByKey.put(newSessions[i].Session_Key__c, rs[i].getId()); }
        else if (bad++ < 3) { System.debug('SEED|session failed: ' + rs[i].getErrors()[0].getMessage()); }
    }
    System.debug('SEED|sessions created=' + (rs.size() - bad));
}
// mark any session we are using as Held
List<Class_Session__c> hold = new List<Class_Session__c>();
for (Class_Session__c c : [SELECT Id, Status__c FROM Class_Session__c WHERE Id IN :sessionByKey.values() AND Status__c != 'Held']) {
    c.Status__c = 'Held'; hold.add(c);
}
if (!hold.isEmpty()) { Database.update(hold, false); }

// attendance: a fixed pattern per student so the demo shows a good, an average and a poor attender
Map<String, Integer> absentEvery = new Map<String, Integer>{
    'Aditi Rao' => 10, 'Bhavna Iyer' => 4, 'Charan Reddy' => 2, 'Ananya Applicant' => 7 };
Set<String> doneKeys = new Set<String>();
for (Attendance_Record__c a : [SELECT Attendance_Key__c FROM Attendance_Record__c WHERE Session__c IN :sessionByKey.values()]) { doneKeys.add(a.Attendance_Key__c); }
List<Attendance_Record__c> recs = new List<Attendance_Record__c>();
for (Id offId : byOffering.keySet()) {
    for (Integer si = 0; si < slots.size(); si++) {
        Id sid = sessionByKey.get(offId + '|' + slots[si].getTime());
        if (sid == null) { continue; }
        for (Course_Registration__c r : byOffering.get(offId)) {
            String k = sid + '|' + r.Id;
            if (doneKeys.contains(k)) { continue; }
            String nm = r.Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name;
            Integer every = absentEvery.containsKey(nm) ? absentEvery.get(nm) : 5;
            Boolean absent = Math.mod(si + nm.length(), every) == 0;
            recs.add(new Attendance_Record__c(Session__c = sid, Registration__c = r.Id, Attendance_Key__c = k,
                Status__c = absent ? 'Absent' : 'Present', Correction_Reason__c = absent ? 'Absent at roll call' : null));
        }
    }
}
Integer made = 0, failed = 0;
if (!recs.isEmpty()) {
    for (Database.SaveResult r : Database.insert(recs, false)) {
        if (r.isSuccess()) { made++; } else if (failed++ < 3) { System.debug('SEED|attendance failed: ' + r.getErrors()[0].getMessage()); }
    }
}
System.debug('SEED|attendance records created=' + made + ' failed=' + failed);
for (AggregateResult ar : [SELECT Registration__r.Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name nm, COUNT(Id) n
        FROM Attendance_Record__c WHERE Status__c = 'Present' GROUP BY Registration__r.Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name LIMIT 20]) {
    System.debug('SEED|' + ar.get('nm') + ' present=' + ar.get('n'));
}
System.debug('SEED|ALL DONE seed6');
