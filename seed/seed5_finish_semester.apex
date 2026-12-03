// SEED 5: the students' older Semester 1 registrations have no result, so SGPA/CGPA never calculated.
// This books past exams for them, marks and publishes (same pattern as seed 3). Re-run until ALL DONE.
List<String> names = new List<String>{'Aditi Rao','Bhavna Iyer','Charan Reddy'};
Map<String, List<Decimal>> cw = new Map<String, List<Decimal>>{
    'Aditi Rao' => new List<Decimal>{35, 37, 33, 36}, 'Bhavna Iyer' => new List<Decimal>{29, 27, 31, 25}, 'Charan Reddy' => new List<Decimal>{20, 14, 24, 17}};
Map<String, List<Decimal>> ex = new Map<String, List<Decimal>>{
    'Aditi Rao' => new List<Decimal>{88, 90, 82, 86}, 'Bhavna Iyer' => new List<Decimal>{70, 72, 60, 66}, 'Charan Reddy' => new List<Decimal>{58, 32, 62, 45}};
List<Course_Registration__c> regs = [SELECT Id, Curriculum_Item__r.Course__c, Semester_Enrollment__r.Term__c FROM Course_Registration__c
    WHERE Current_Result__c = null AND Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name IN :names];
System.debug('SEED|registrations without a result: ' + regs.size());
if (regs.isEmpty()) { System.debug('SEED|ALL DONE seed5'); return; }

Set<Id> regIds = new Set<Id>(); Set<Id> courseIds = new Set<Id>(); Set<Id> termIds = new Set<Id>();
for (Course_Registration__c r : regs) { regIds.add(r.Id); courseIds.add(r.Curriculum_Item__r.Course__c); termIds.add(r.Semester_Enrollment__r.Term__c); }
Set<Id> hasBooking = new Set<Id>(); Set<Id> sitIds = new Set<Id>();
for (Exam_Registration__c e : [SELECT Registration__c, Sitting__c FROM Exam_Registration__c WHERE Registration__c IN :regIds]) { hasBooking.add(e.Registration__c); sitIds.add(e.Sitting__c); }
Map<String, Exam_Sitting__c> sitByKey = new Map<String, Exam_Sitting__c>();
for (Exam_Sitting__c s : [SELECT Id, Course__c, Term__c FROM Exam_Sitting__c WHERE Course__c IN :courseIds AND Term__c IN :termIds AND Exam_Type__c = 'Regular']) { sitByKey.put(s.Course__c + '|' + s.Term__c, s); sitIds.add(s.Id); }
Integer k = 0;
List<Exam_Sitting__c> newSits = new List<Exam_Sitting__c>();
for (Course_Registration__c r : regs) {
    String key = r.Curriculum_Item__r.Course__c + '|' + r.Semester_Enrollment__r.Term__c;
    if (!sitByKey.containsKey(key) && !hasBooking.contains(r.Id)) {
        Datetime t = System.now().addDays(-20 + k); k++;
        Exam_Sitting__c s = new Exam_Sitting__c(Capacity__c = 60, Course__c = r.Curriculum_Item__r.Course__c, Term__c = r.Semester_Enrollment__r.Term__c,
            Starts_At__c = t, Ends_At__c = t.addHours(3), Status__c = 'Open', Exam_Type__c = 'Regular', Raw_Max__c = 100);
        newSits.add(s); sitByKey.put(key, s);
    }
}
insert newSits;
List<Exam_Registration__c> ers = new List<Exam_Registration__c>();
for (Course_Registration__c r : regs) {
    if (hasBooking.contains(r.Id)) continue;
    Exam_Sitting__c s = sitByKey.get(r.Curriculum_Item__r.Course__c + '|' + r.Semester_Enrollment__r.Term__c);
    ers.add(new Exam_Registration__c(Registration__c = r.Id, Sitting__c = s.Id, Status__c = 'Registered', Registered_At__c = System.now().addDays(-30), Booking_Key__c = r.Id + '|' + s.Id));
    sitIds.add(s.Id);
}
insert ers;
// make sure every sitting is in the past so marking can open
List<Exam_Sitting__c> sits = [SELECT Id, Starts_At__c, Status__c FROM Exam_Sitting__c WHERE Id IN :sitIds ORDER BY Course__r.Name];
List<Exam_Sitting__c> back = new List<Exam_Sitting__c>();
for (Exam_Sitting__c s : sits) { if (s.Starts_At__c > System.now().addDays(-1)) { s.Starts_At__c = System.now().addDays(-15); s.Ends_At__c = System.now().addDays(-15).addHours(3); back.add(s); } }
update back;
for (Integer i = 0; i < sits.size(); i++) {
    if (Limits.getQueries() > 55) { System.debug('SEED|RUN AGAIN'); return; }
    Id sid = sits[i].Id;
    try { ResultService.openMarking(sid); } catch (Exception e) { System.debug('SEED|open ' + i + ': ' + e.getMessage()); }
    List<Result_Attempt__c> ras = [SELECT Id, Exam_Registration__r.Registration__r.Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name
        FROM Result_Attempt__c WHERE Exam_Registration__r.Sitting__c = :sid AND Status__c = 'Draft'];
    if (ras.isEmpty()) continue;
    for (Result_Attempt__c r : ras) {
        String nm = r.Exam_Registration__r.Registration__r.Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name;
        r.Coursework_Points__c = cw.containsKey(nm) ? cw.get(nm)[Math.mod(i, 4)] : 30;
        r.Exam_Raw_Score__c = ex.containsKey(nm) ? ex.get(nm)[Math.mod(i, 4)] : 70;
    }
    update ras;
    try { System.debug('SEED|publish ' + i + ': ' + ResultService.publish(sid)); } catch (Exception e) { System.debug('SEED|publish ' + i + ' failed: ' + e.getMessage()); }
}
System.debug('SEED|ALL DONE seed5 (re-run once to confirm 0 registrations without a result)');
