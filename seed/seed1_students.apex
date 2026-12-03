// SEED 1: gives Aditi, Bhavna and Charan a semester, 4 courses, offerings and past exam bookings.
// Safe to run twice. Look for lines starting SEED| in the output.
List<String> names = new List<String>{'Aditi Rao','Bhavna Iyer','Charan Reddy'};
List<Program_Enrollment__c> pes = [SELECT Id, Student__c, Student__r.Name, Intake__r.Campus__c, Intake__r.Curriculum__c, Intake__r.Curriculum__r.Program__r.Department__c
    FROM Program_Enrollment__c WHERE Student__r.Name IN :names];
System.debug('SEED|enrolments found: ' + pes.size());
if (pes.isEmpty()) { System.debug('SEED|STOP no enrolments for the three students'); return; }

Id curId = pes[0].Intake__r.Curriculum__c;
Id deptId = pes[0].Intake__r.Curriculum__r.Program__r.Department__c;
Id campusId = pes[0].Intake__r.Campus__c;

// 4 core courses in semester 1 of the curriculum (create what is missing)
List<Curriculum_Item__c> items = [SELECT Id, Credits__c, Course__c, Course__r.Name FROM Curriculum_Item__c
    WHERE Curriculum__c = :curId AND Semester_No__c = 1 AND Slot_Type__c = 'Core' ORDER BY Slot_Code__c LIMIT 4];
List<String> cn = new List<String>{'Engineering Mathematics','Programming Fundamentals','Digital Electronics','Communication Skills'};
Integer n = items.size();
while (items.size() < 4) {
    Integer i = items.size();
    Course__c c = new Course__c(Name = 'Demo ' + cn[i], Department__c = deptId, Active__c = true, Code__c = 'DM10' + (i + 1),
        Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'DEMO-' + curId + '-' + i);
    insert c;
    Curriculum_Item__c it = new Curriculum_Item__c(Curriculum__c = curId, Course__c = c.Id, Credits__c = 4, Semester_No__c = 1,
        Slot_Code__c = 'DM1-' + (i + 1), Slot_Type__c = 'Core', Item_Key__c = 'DEMO|' + curId + '|' + i);
    insert it;
    items.add([SELECT Id, Credits__c, Course__c, Course__r.Name FROM Curriculum_Item__c WHERE Id = :it.Id]);
}

// term
List<Academic_Term__c> ts = [SELECT Id FROM Academic_Term__c WHERE Code__c = 'DEMO1'];
Academic_Term__c term = ts.isEmpty() ? new Academic_Term__c(Name = 'Demo Term Aug-Dec 2026', Academic_Year__c = '2026-27', Code__c = 'DEMO1',
    Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1') : ts[0];
if (ts.isEmpty()) { insert term; }

// offerings (teacher = you for now; seed 2 hands them to the faculty user)
Map<Id, Course_Offering__c> offByCourse = new Map<Id, Course_Offering__c>();
for (Course_Offering__c o : [SELECT Id, Course__c FROM Course_Offering__c WHERE Offering_Key__c LIKE 'DEMO|%']) { offByCourse.put(o.Course__c, o); }
List<Course_Offering__c> newOffs = new List<Course_Offering__c>();
for (Curriculum_Item__c it : items) {
    if (!offByCourse.containsKey(it.Course__c)) {
        Course_Offering__c o = new Course_Offering__c(Campus__c = campusId, Capacity__c = 60, Course__c = it.Course__c, Instructor__c = UserInfo.getUserId(),
            Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'DEMO|' + it.Course__c);
        newOffs.add(o); offByCourse.put(it.Course__c, o);
    }
}
insert newOffs;

// exam sittings, 3 weeks ago (so results can be marked)
Map<Id, Exam_Sitting__c> sitByCourse = new Map<Id, Exam_Sitting__c>();
for (Exam_Sitting__c s : [SELECT Id, Course__c FROM Exam_Sitting__c WHERE Term__c = :term.Id AND Exam_Type__c = 'Regular']) { sitByCourse.put(s.Course__c, s); }
List<Exam_Sitting__c> newSits = new List<Exam_Sitting__c>();
for (Integer i = 0; i < items.size(); i++) {
    Id cid = items[i].Course__c;
    if (!sitByCourse.containsKey(cid)) {
        Datetime t = System.now().addDays(-21 + i);
        Exam_Sitting__c s = new Exam_Sitting__c(Capacity__c = 60, Course__c = cid, Term__c = term.Id, Starts_At__c = t, Ends_At__c = t.addHours(3),
            Status__c = 'Open', Exam_Type__c = 'Regular', Raw_Max__c = 100);
        newSits.add(s); sitByCourse.put(cid, s);
    }
}
insert newSits;

// per student: semester enrolment, registrations, exam bookings
for (Program_Enrollment__c pe : pes) {
    List<Semester_Enrollment__c> ses = [SELECT Id FROM Semester_Enrollment__c WHERE Program_Enrollment__c = :pe.Id AND Semester_No__c = 1];
    Semester_Enrollment__c se = ses.isEmpty() ? new Semester_Enrollment__c(Program_Enrollment__c = pe.Id, Semester_No__c = 1, Term__c = term.Id,
        Status__c = 'Registered', Enrollment_Key__c = pe.Id + '|1') : ses[0];
    if (ses.isEmpty()) { insert se; }
    Map<Id, Course_Registration__c> regByItem = new Map<Id, Course_Registration__c>();
    for (Course_Registration__c r : [SELECT Id, Curriculum_Item__c, Offering__c FROM Course_Registration__c WHERE Semester_Enrollment__c = :se.Id]) { regByItem.put(r.Curriculum_Item__c, r); }
    List<Course_Registration__c> toIns = new List<Course_Registration__c>();
    List<Course_Registration__c> toFix = new List<Course_Registration__c>();
    for (Curriculum_Item__c it : items) {
        Course_Registration__c r = regByItem.get(it.Id);
        if (r == null) { toIns.add(new Course_Registration__c(Semester_Enrollment__c = se.Id, Curriculum_Item__c = it.Id, Offering__c = offByCourse.get(it.Course__c).Id,
            Credits__c = it.Credits__c, Status__c = 'Confirmed', Open_Key__c = pe.Id + '|' + it.Id)); }
        else if (r.Offering__c == null) { r.Offering__c = offByCourse.get(it.Course__c).Id; toFix.add(r); }
    }
    insert toIns; update toFix;
    List<Exam_Registration__c> ers = new List<Exam_Registration__c>();
    for (Course_Registration__c r : [SELECT Id, Curriculum_Item__r.Course__c FROM Course_Registration__c WHERE Semester_Enrollment__c = :se.Id]) {
        Exam_Sitting__c s = sitByCourse.get(r.Curriculum_Item__r.Course__c);
        if (s == null) continue;
        String bk = r.Id + '|' + s.Id;
        if ([SELECT COUNT() FROM Exam_Registration__c WHERE Booking_Key__c = :bk] == 0) {
            ers.add(new Exam_Registration__c(Registration__c = r.Id, Sitting__c = s.Id, Status__c = 'Registered', Registered_At__c = System.now().addDays(-30), Booking_Key__c = bk));
        }
    }
    insert ers;
    System.debug('SEED|' + pe.Student__r.Name + ' registrations ' + (regByItem.size() + toIns.size()) + ', exam bookings added ' + ers.size());
}
System.debug('SEED|DONE seed1. Next: seed2_attendance.apex');
