/** ResultServiceTest - marking, grading rules, SGPA/CGPA, and the safety checks. */
@IsTest
private class ResultServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Res Campus', Code__c = 'RC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Res Dept', Code__c = 'RD', Active__c = true, Course_Code_Prefix__c = 'TS');
        insert dept;
        Program__c prog = new Program__c(Name = 'Res Program', Code__c = 'RP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Res Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'RP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Res Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'RES-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;
        List<Course__c> courses = new List<Course__c>{
            new Course__c(Name = 'Res Maths', Department__c = dept.Id, Active__c = true, Code__c = 'RM101', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'RES-A'),
            new Course__c(Name = 'Res Physics', Department__c = dept.Id, Active__c = true, Code__c = 'RP102', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'RES-B')};
        for (Course__c c : courses) { insert c; }   // one at a time: the course-code flow numbers each course from the previous one
        List<Curriculum_Item__c> items = new List<Curriculum_Item__c>{
            new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = courses[0].Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'R1-A', Slot_Type__c = 'Core', Item_Key__c = 'RES|R1-A'),
            new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = courses[1].Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'R1-B', Slot_Type__c = 'Core', Item_Key__c = 'RES|R1-B')};
        insert items;
        Academic_Term__c term = new Academic_Term__c(Name = 'Res Term', Academic_Year__c = '2026-27', Code__c = 'RT1',
            Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1');
        insert term;
        List<Course_Offering__c> offs = new List<Course_Offering__c>{
            new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = courses[0].Id, Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'RES|A'),
            new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = courses[1].Id, Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'RES|B')};
        insert offs;
        Contact student = new Contact(FirstName = 'Res', LastName = 'Student', Email = 'resstudent@example.com');
        insert student;
        Program_Enrollment__c pe = new Program_Enrollment__c(Student__c = student.Id, Intake__c = intake.Id, Starts_On__c = Date.newInstance(2026, 8, 1),
            Ends_On__c = Date.newInstance(2030, 8, 1), Status__c = 'Active', Enrollment_type__c = 'Primary', Origin_Key__c = 'RESTEST|1');
        insert pe;
        Semester_Enrollment__c se = new Semester_Enrollment__c(Program_Enrollment__c = pe.Id, Semester_No__c = 1, Term__c = term.Id, Status__c = 'Registered', Enrollment_Key__c = pe.Id + '|1');
        insert se;
        List<Course_Registration__c> regs = new List<Course_Registration__c>{
            new Course_Registration__c(Semester_Enrollment__c = se.Id, Curriculum_Item__c = items[0].Id, Offering__c = offs[0].Id, Credits__c = 4, Status__c = 'Confirmed', Open_Key__c = pe.Id + '|' + items[0].Id),
            new Course_Registration__c(Semester_Enrollment__c = se.Id, Curriculum_Item__c = items[1].Id, Offering__c = offs[1].Id, Credits__c = 4, Status__c = 'Confirmed', Open_Key__c = pe.Id + '|' + items[1].Id)};
        insert regs;
        Datetime day = System.now().addDays(-2);
        List<Exam_Sitting__c> sits = new List<Exam_Sitting__c>{
            new Exam_Sitting__c(Capacity__c = 10, Course__c = courses[0].Id, Term__c = term.Id, Starts_At__c = day, Ends_At__c = day.addHours(3), Status__c = 'Open', Exam_Type__c = 'Regular', Raw_Max__c = 100),
            new Exam_Sitting__c(Capacity__c = 11, Course__c = courses[1].Id, Term__c = term.Id, Starts_At__c = day.addDays(1), Ends_At__c = day.addDays(1).addHours(3), Status__c = 'Open', Exam_Type__c = 'Regular', Raw_Max__c = 100)};
        insert sits;
        insert new List<Exam_Registration__c>{
            new Exam_Registration__c(Registration__c = regs[0].Id, Sitting__c = sits[0].Id, Status__c = 'Registered', Registered_At__c = System.now(), Booking_Key__c = regs[0].Id + '|' + sits[0].Id),
            new Exam_Registration__c(Registration__c = regs[1].Id, Sitting__c = sits[1].Id, Status__c = 'Registered', Registered_At__c = System.now(), Booking_Key__c = regs[1].Id + '|' + sits[1].Id)};
    }

    private static Id sitting(Integer cap) { return [SELECT Id FROM Exam_Sitting__c WHERE Capacity__c = :cap].Id; }   // Maths = 10, Physics = 11

    private static void mark(Id sittingId, Decimal coursework, Decimal exam) {
        Result_Attempt__c r = [SELECT Id FROM Result_Attempt__c WHERE Exam_Registration__r.Sitting__c = :sittingId];
        r.Coursework_Points__c = coursework;
        r.Exam_Raw_Score__c = exam;
        update r;
    }

    @IsTest
    static void openingMarkingCreatesSheetsOnceAndMarksTheSemesterPending() {
        String a = ResultService.openMarking(sitting(10));
        String b = ResultService.openMarking(sitting(10));
        System.assert(a.contains('1 result sheets'), a);
        System.assert(b.contains('already open'), b);
        System.assertEquals(1, [SELECT COUNT() FROM Result_Attempt__c WHERE Status__c = 'Draft']);
        System.assertEquals('Completed', [SELECT Status__c FROM Exam_Sitting__c WHERE Capacity__c = 10].Status__c);
        System.assertEquals('Sat', [SELECT Status__c FROM Exam_Registration__c WHERE Sitting__r.Capacity__c = 10].Status__c);
        System.assertEquals('Results Pending', [SELECT Status__c FROM Semester_Enrollment__c].Status__c);
    }

    @IsTest
    static void publishingGradesTheResultsAndComputesSgpaAndCgpa() {
        ResultService.openMarking(sitting(10));
        ResultService.openMarking(sitting(11));
        mark(sitting(10), 36, 90);     // 36 + 54 = 90 -> S, 10 points
        mark(sitting(11), 20, 30);     // 20 + 18 = 38, exam only 30% -> Fail
        String first = ResultService.publish(sitting(10));
        System.assertEquals('Results Pending', [SELECT Status__c FROM Semester_Enrollment__c].Status__c, 'Physics is still unpublished');
        ResultService.publish(sitting(11));
        Result_Attempt__c maths = [SELECT Grade_Code__c, Grade_Points__c, Outcome__c, Total_Percent__c, Status__c FROM Result_Attempt__c WHERE Exam_Registration__r.Sitting__r.Capacity__c = 10];
        System.assertEquals('S', maths.Grade_Code__c);
        System.assertEquals(10, maths.Grade_Points__c);
        System.assertEquals('Pass', maths.Outcome__c);
        Result_Attempt__c phys = [SELECT Grade_Code__c, Outcome__c, Total_Percent__c FROM Result_Attempt__c WHERE Exam_Registration__r.Sitting__r.Capacity__c = 11];
        System.assertEquals('F', phys.Grade_Code__c);
        System.assertEquals('Fail', phys.Outcome__c);
        System.assertEquals(38, phys.Total_Percent__c);
        Semester_Enrollment__c se = [SELECT Status__c, SGPA__c FROM Semester_Enrollment__c];
        System.assertEquals('Results Published', se.Status__c);
        System.assertEquals(5.00, se.SGPA__c, '(4 x 10 + 4 x 0) / 8');
        System.assertEquals(5.00, [SELECT CGPA__c FROM Program_Enrollment__c].CGPA__c);
        System.assertEquals(2, [SELECT COUNT() FROM Course_Registration__c WHERE Status__c = 'Completed' AND Current_Result__c != null]);
        System.assert(ResultService.publish(sitting(10)).startsWith('Nothing to publish'), 'Publishing twice changes nothing');
    }

    @IsTest
    static void missingOrOutOfRangeMarksStopThePublish() {
        ResultService.openMarking(sitting(10));
        Boolean missing = false;
        try { ResultService.publish(sitting(10)); } catch (ResultService.ResultException e) { missing = e.getMessage().contains('no marks'); }
        System.assert(missing, 'Blank marks are refused');
        mark(sitting(10), 50, 80);
        Boolean range = false;
        try { ResultService.publish(sitting(10)); } catch (ResultService.ResultException e) { range = e.getMessage().contains('out of range'); }
        System.assert(range, 'Coursework above 40 is refused');
        System.assertEquals(0, [SELECT COUNT() FROM Result_Attempt__c WHERE Status__c = 'Published']);
    }

    @IsTest
    static void aNoShowGetsAnFWithoutMarks() {
        Exam_Registration__c er = [SELECT Id FROM Exam_Registration__c WHERE Sitting__r.Capacity__c = 10];
        er.Status__c = 'No Show';
        update er;
        ResultService.openMarking(sitting(10));
        ResultService.publish(sitting(10));
        Result_Attempt__c r = [SELECT Outcome__c, Grade_Code__c, Grade_Points__c FROM Result_Attempt__c WHERE Exam_Registration__r.Sitting__r.Capacity__c = 10];
        System.assertEquals('No Show', r.Outcome__c);
        System.assertEquals('F', r.Grade_Code__c);
        System.assertEquals(0, r.Grade_Points__c);
    }

    @IsTest
    static void gradeTableMatchesThePolicy() {
        System.assertEquals('S', ResultService.gradeFor(90));
        System.assertEquals('A', ResultService.gradeFor(80));
        System.assertEquals('B', ResultService.gradeFor(70));
        System.assertEquals('E', ResultService.gradeFor(40));
        System.assertEquals('F', ResultService.gradeFor(39.99));
        System.assertEquals(9, ResultService.pointsFor(85));
        System.assertEquals(0, ResultService.pointsFor(10));
    }

    @IsTest
    static void actionsReturnPlainMessagesInsteadOfCrashing() {
        AdmissionActions.Req req = new AdmissionActions.Req();
        req.recordId = sitting(10);
        List<AdmissionActions.Res> open = ResultOpenMarkingAction.run(new List<AdmissionActions.Req>{req});
        System.assert(open[0].message.contains('result sheets'), open[0].message);
        List<AdmissionActions.Res> pub = ResultPublishAction.run(new List<AdmissionActions.Req>{req});
        System.assert(pub[0].message.contains('no marks'), pub[0].message);
    }
}