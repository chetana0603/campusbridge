/** ExamServiceTest - booking, hall ticket, capacity, clash, withdrawal and repeat-safety. */
@IsTest
private class ExamServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Ex Campus', Code__c = 'EC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Ex Dept', Code__c = 'ED', Active__c = true, Course_Code_Prefix__c = 'TS');
        insert dept;
        Program__c prog = new Program__c(Name = 'Ex Program', Code__c = 'EP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Ex Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'EP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Ex Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'EX-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;
        List<Course__c> courses = new List<Course__c>{
            new Course__c(Name = 'Ex Maths', Department__c = dept.Id, Active__c = true, Code__c = 'EM101', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'EX-A'),
            new Course__c(Name = 'Ex Physics', Department__c = dept.Id, Active__c = true, Code__c = 'EP102', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'EX-B')};
        for (Course__c c : courses) { insert c; }   // one at a time: the course-code flow numbers each course from the previous one
        List<Curriculum_Item__c> items = new List<Curriculum_Item__c>{
            new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = courses[0].Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'E1-A', Slot_Type__c = 'Core', Item_Key__c = 'EX|E1-A'),
            new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = courses[1].Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'E1-B', Slot_Type__c = 'Core', Item_Key__c = 'EX|E1-B')};
        insert items;
        Academic_Term__c term = new Academic_Term__c(Name = 'Ex Term', Academic_Year__c = '2026-27', Code__c = 'ET1',
            Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1');
        insert term;
        List<Course_Offering__c> offs = new List<Course_Offering__c>{
            new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = courses[0].Id, Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'EX|A'),
            new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = courses[1].Id, Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'EX|B')};
        insert offs;
        Contact student = new Contact(FirstName = 'Exam', LastName = 'Student', Email = 'examstudent@example.com');
        insert student;
        Program_Enrollment__c pe = new Program_Enrollment__c(Student__c = student.Id, Intake__c = intake.Id, Starts_On__c = Date.newInstance(2026, 8, 1),
            Ends_On__c = Date.newInstance(2030, 8, 1), Status__c = 'Active', Enrollment_type__c = 'Primary', Origin_Key__c = 'EXTEST|1');
        insert pe;
        Semester_Enrollment__c se = new Semester_Enrollment__c(Program_Enrollment__c = pe.Id, Semester_No__c = 1, Term__c = term.Id, Status__c = 'Registered', Enrollment_Key__c = pe.Id + '|1');
        insert se;
        insert new List<Course_Registration__c>{
            new Course_Registration__c(Semester_Enrollment__c = se.Id, Curriculum_Item__c = items[0].Id, Offering__c = offs[0].Id, Credits__c = 4, Status__c = 'Confirmed', Open_Key__c = pe.Id + '|' + items[0].Id),
            new Course_Registration__c(Semester_Enrollment__c = se.Id, Curriculum_Item__c = items[1].Id, Offering__c = offs[1].Id, Credits__c = 4, Status__c = 'Confirmed', Open_Key__c = pe.Id + '|' + items[1].Id)};
        Datetime day = System.now().addDays(10);
        insert new List<Exam_Sitting__c>{
            new Exam_Sitting__c(Capacity__c = 1, Course__c = courses[0].Id, Term__c = term.Id, Starts_At__c = day, Ends_At__c = day.addHours(3), Status__c = 'Open', Exam_Type__c = 'Regular', Withdrawal_Close__c = day.addDays(-2)),
            new Exam_Sitting__c(Capacity__c = 5, Course__c = courses[1].Id, Term__c = term.Id, Starts_At__c = day.addHours(1), Ends_At__c = day.addHours(4), Status__c = 'Open', Exam_Type__c = 'Regular'),
            new Exam_Sitting__c(Capacity__c = 6, Course__c = courses[1].Id, Term__c = term.Id, Starts_At__c = day.addDays(2), Ends_At__c = day.addDays(2).addHours(3), Status__c = 'Open', Exam_Type__c = 'Regular')};
    }

    private static Id regFor(String courseName) { return [SELECT Id FROM Course_Registration__c WHERE Offering__r.Course__r.Name = :courseName].Id; }
    // Sitting Name is auto-numbered, so the three test sittings are told apart by capacity: Maths 1, Physics Final 5, Physics Later 6
    private static Id sitting(String name) {
        Integer cap = name == 'Maths Final' ? 1 : (name == 'Physics Final' ? 5 : 6);
        return [SELECT Id FROM Exam_Sitting__c WHERE Capacity__c = :cap].Id;
    }

    @IsTest
    static void bookingIssuesAHallTicketAndIsRepeatSafe() {
        String a = ExamService.book(regFor('Ex Maths'), sitting('Maths Final'));
        String b = ExamService.book(regFor('Ex Maths'), sitting('Maths Final'));
        System.assert(a.startsWith('Booked. Hall ticket HT00001'), a);
        System.assert(b.startsWith('Already booked'), b);
        Exam_Registration__c er = [SELECT Status__c, Ticket_Status__c, Ticket_Number__c FROM Exam_Registration__c];
        System.assertEquals('Registered', er.Status__c);
        System.assertEquals('Issued', er.Ticket_Status__c);
        System.assertEquals(1, [SELECT COUNT() FROM Exam_Registration__c]);
    }

    @IsTest
    static void aFullExamIsRefused() {
        Contact other = new Contact(FirstName = 'Second', LastName = 'Student', Email = 'second@example.com');
        insert other;
        Program_Enrollment__c pe0 = [SELECT Intake__c FROM Program_Enrollment__c LIMIT 1];
        Program_Enrollment__c pe2 = new Program_Enrollment__c(Student__c = other.Id, Intake__c = pe0.Intake__c, Starts_On__c = Date.newInstance(2026, 8, 1),
            Ends_On__c = Date.newInstance(2030, 8, 1), Status__c = 'Active', Enrollment_type__c = 'Primary', Origin_Key__c = 'EXTEST|2');
        insert pe2;
        Academic_Term__c term = [SELECT Id FROM Academic_Term__c];
        Semester_Enrollment__c se2 = new Semester_Enrollment__c(Program_Enrollment__c = pe2.Id, Semester_No__c = 1, Term__c = term.Id, Status__c = 'Registered', Enrollment_Key__c = pe2.Id + '|1');
        insert se2;
        Course_Registration__c r1 = [SELECT Curriculum_Item__c, Offering__c FROM Course_Registration__c WHERE Offering__r.Course__r.Name = 'Ex Maths'];
        Course_Registration__c r2 = new Course_Registration__c(Semester_Enrollment__c = se2.Id, Curriculum_Item__c = r1.Curriculum_Item__c, Offering__c = r1.Offering__c,
            Credits__c = 4, Status__c = 'Confirmed', Open_Key__c = pe2.Id + '|' + r1.Curriculum_Item__c);
        insert r2;
        ExamService.book(r1.Id, sitting('Maths Final'));   // takes the only seat
        Boolean refused = false;
        try { ExamService.book(r2.Id, sitting('Maths Final')); } catch (ExamService.ExamException e) { refused = e.getMessage().contains('full'); }
        System.assert(refused);
    }

    @IsTest
    static void twoExamsAtTheSameTimeClash() {
        ExamService.book(regFor('Ex Maths'), sitting('Maths Final'));
        Boolean refused = false;
        try { ExamService.book(regFor('Ex Physics'), sitting('Physics Final')); } catch (ExamService.ExamException e) { refused = e.getMessage().contains('Clashes'); }
        System.assert(refused, 'Overlapping exams are refused');
        System.assert(ExamService.book(regFor('Ex Physics'), sitting('Physics Later')).startsWith('Booked'));
    }

    @IsTest
    static void wrongCourseOrClosedSittingIsRefused() {
        Boolean wrongCourse = false;
        try { ExamService.book(regFor('Ex Maths'), sitting('Physics Later')); } catch (ExamService.ExamException e) { wrongCourse = e.getMessage().contains('not the course'); }
        System.assert(wrongCourse);
        Exam_Sitting__c s = [SELECT Id FROM Exam_Sitting__c WHERE Capacity__c = 1];
        s.Status__c = 'Closed';
        update s;
        Boolean closed = false;
        try { ExamService.book(regFor('Ex Maths'), s.Id); } catch (ExamService.ExamException e) { closed = e.getMessage().contains('not open'); }
        System.assert(closed);
    }

    @IsTest
    static void withdrawingFreesTheSeatAndAllowsRebooking() {
        ExamService.book(regFor('Ex Maths'), sitting('Maths Final'));
        Id erId = [SELECT Id FROM Exam_Registration__c].Id;
        String w1 = ExamService.withdraw(erId, 'Medical');
        String w2 = ExamService.withdraw(erId, 'Medical');
        System.assert(w1.startsWith('Withdrawn'), w1);
        System.assert(w2.startsWith('Already'), w2);
        System.assertEquals('Revoked', [SELECT Ticket_Status__c FROM Exam_Registration__c WHERE Id = :erId].Ticket_Status__c);
        System.assert(ExamService.book(regFor('Ex Maths'), sitting('Maths Final')).startsWith('Booked'), 'Seat is free again');
        System.assertEquals(2, [SELECT COUNT() FROM Exam_Registration__c]);
        System.assertEquals(2, [SELECT Revision_Number__c FROM Exam_Registration__c WHERE Status__c = 'Registered'].Revision_Number__c);
    }

    @IsTest
    static void withdrawalAfterTheDeadlineIsRefused() {
        ExamService.book(regFor('Ex Maths'), sitting('Maths Final'));
        Exam_Sitting__c s = [SELECT Id FROM Exam_Sitting__c WHERE Capacity__c = 1];
        s.Withdrawal_Close__c = System.now().addDays(-1);
        update s;
        Boolean refused = false;
        try { ExamService.withdraw([SELECT Id FROM Exam_Registration__c].Id, 'Late'); } catch (ExamService.ExamException e) { refused = e.getMessage().contains('deadline'); }
        System.assert(refused);
    }
}