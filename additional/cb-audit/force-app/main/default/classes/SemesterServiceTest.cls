/** SemesterServiceTest - proves semester start registers courses, enforces the backlog gate, and checks seats and windows. */
@IsTest
private class SemesterServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Sem Campus', Code__c = 'SC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Sem Dept', Code__c = 'SD', Active__c = true, Course_Code_Prefix__c = 'TS');
        insert dept;
        Program__c prog = new Program__c(Name = 'Sem Program', Code__c = 'SP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Sem Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'SP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Sem Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'SEM-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;

        List<Course__c> courses = new List<Course__c>{
            new Course__c(Name = 'Maths A', Department__c = dept.Id, Active__c = true, Code__c = 'SM101', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'SEM-A'),
            new Course__c(Name = 'Physics B', Department__c = dept.Id, Active__c = true, Code__c = 'SP102', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'SEM-B')};
        for (Course__c c : courses) { insert c; }   // one at a time: the course-code flow numbers each course from the previous one
        insert new List<Curriculum_Item__c>{
            new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = courses[0].Id, Credits__c = 12, Semester_No__c = 1, Slot_Code__c = 'S1-A', Slot_Type__c = 'Core', Item_Key__c = 'SEM|S1-A'),
            new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = courses[1].Id, Credits__c = 12, Semester_No__c = 1, Slot_Code__c = 'S1-B', Slot_Type__c = 'Core', Item_Key__c = 'SEM|S1-B')};

        List<Academic_Term__c> terms = new List<Academic_Term__c>{
            new Academic_Term__c(Name = 'Sem Term 1', Academic_Year__c = '2026-27', Code__c = 'ST1', Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1'),
            new Academic_Term__c(Name = 'Sem Term 2', Academic_Year__c = '2026-27', Code__c = 'ST2', Start_date__c = Date.newInstance(2027, 1, 10), End_date__c = Date.newInstance(2027, 5, 15), Term_In_Year__c = '2')};
        insert terms;
        insert new List<Course_Offering__c>{
            new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = courses[0].Id, Section_Code__c = 'A', Term__c = terms[0].Id, Status__c = 'Published', Offering_Key__c = 'SEM|A|T1'),
            new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = courses[1].Id, Section_Code__c = 'A', Term__c = terms[0].Id, Status__c = 'Published', Offering_Key__c = 'SEM|B|T1')};

        Contact student = new Contact(FirstName = 'Sem', LastName = 'Student', Email = 'semstudent@example.com');
        insert student;
        insert new Program_Enrollment__c(Student__c = student.Id, Intake__c = intake.Id, Starts_On__c = Date.newInstance(2026, 8, 1),
            Ends_On__c = Date.newInstance(2030, 8, 1), Status__c = 'Active', Enrollment_type__c = 'Primary', Origin_Key__c = 'SEMTEST|1');
    }

    private static Program_Enrollment__c pe() { return [SELECT Id FROM Program_Enrollment__c LIMIT 1]; }
    private static Academic_Term__c term(String name) { return [SELECT Id FROM Academic_Term__c WHERE Name = :name]; }

    @IsTest
    static void startRegistersCoreCoursesAndIsRepeatable() {
        String first = SemesterService.start(pe().Id, term('Sem Term 1').Id);
        String second = SemesterService.start(pe().Id, term('Sem Term 1').Id);
        System.assert(first.startsWith('Registered 2 courses'), first);
        System.assert(second.startsWith('Already started'), second);
        Semester_Enrollment__c se = [SELECT Semester_No__c, Status__c FROM Semester_Enrollment__c];
        System.assertEquals(1, se.Semester_No__c);
        System.assertEquals('Registered', se.Status__c);
        System.assertEquals(2, [SELECT COUNT() FROM Course_Registration__c WHERE Status__c = 'Confirmed']);
    }

    @IsTest
    static void studentOverTheBacklogLimitIsBlocked() {
        Program_Enrollment__c p = pe();
        Academic_Term__c t1 = term('Sem Term 1');
        Semester_Enrollment__c se1 = new Semester_Enrollment__c(Program_Enrollment__c = p.Id, Semester_No__c = 1, Term__c = t1.Id, Status__c = 'Results Published', Enrollment_Key__c = p.Id + '|1');
        insert se1;
        List<Curriculum_Item__c> items = [SELECT Id, Course__c FROM Curriculum_Item__c];
        List<Course_Registration__c> regs = new List<Course_Registration__c>();
        for (Curriculum_Item__c i : items) {
            regs.add(new Course_Registration__c(Semester_Enrollment__c = se1.Id, Curriculum_Item__c = i.Id,
                Offering__c = [SELECT Id FROM Course_Offering__c WHERE Course__c = :i.Course__c LIMIT 1].Id, Credits__c = 12, Status__c = 'Completed'));
        }
        insert regs;
        Exam_Sitting__c sit = new Exam_Sitting__c(Capacity__c = 50, Course__c = items[0].Course__c, Term__c = t1.Id,
            Starts_At__c = System.now().addDays(-10), Ends_At__c = System.now().addDays(-10).addHours(3), Status__c = 'Completed', Exam_Type__c = 'Regular');
        insert sit;
        for (Course_Registration__c r : regs) {
            Exam_Registration__c er = new Exam_Registration__c(Registration__c = r.Id, Sitting__c = sit.Id, Status__c = 'Sat');
            insert er;
            Result_Attempt__c ra = new Result_Attempt__c(Exam_Registration__c = er.Id, Outcome__c = 'Fail', Status__c = 'Published', Grade_Code__c = 'F', Revision_No__c = 1);
            insert ra;
            r.Current_Result__c = ra.Id;
        }
        update regs;
        System.assertEquals(24, SemesterService.backlogCredits(p.Id));

        String result = SemesterService.start(p.Id, term('Sem Term 2').Id);
        System.assert(result.startsWith('Blocked'), result);
        System.assertEquals('Blocked', [SELECT Status__c FROM Semester_Enrollment__c WHERE Semester_No__c = 2].Status__c);
        System.assertEquals(0, [SELECT COUNT() FROM Course_Registration__c WHERE Semester_Enrollment__r.Semester_No__c = 2]);
    }

    @IsTest
    static void aFullOfferingStopsTheWholeRegistration() {
        Course_Offering__c o = [SELECT Id, Capacity__c FROM Course_Offering__c LIMIT 1];
        o.Capacity__c = 0;
        update o;
        Boolean refused = false;
        try { SemesterService.start(pe().Id, term('Sem Term 1').Id); } catch (SemesterService.SemesterException e) { refused = e.getMessage().contains('free seat'); }
        System.assert(refused, 'No seat means no registration at all');
        System.assertEquals(0, [SELECT COUNT() FROM Semester_Enrollment__c]);
    }

    @IsTest
    static void registrationOutsideTheWindowIsRefused() {
        Academic_Term__c t = term('Sem Term 1');
        t.Registration_Close__c = System.now().addDays(-1);
        update t;
        Boolean refused = false;
        try { SemesterService.start(pe().Id, t.Id); } catch (SemesterService.SemesterException e) { refused = e.getMessage().contains('closed'); }
        System.assert(refused);
    }

    @IsTest
    static void batchAndActionStartEveryActiveStudent() {
        AdmissionActions.Req req = new AdmissionActions.Req();
        req.recordId = term('Sem Term 1').Id;
        Test.startTest();
        List<AdmissionActions.Res> res = SemesterStartAction.run(new List<AdmissionActions.Req>{req});
        Test.stopTest();
        System.assert(res[0].message.contains('1 active students'), res[0].message);
        System.assertEquals(1, [SELECT COUNT() FROM Semester_Enrollment__c WHERE Status__c = 'Registered']);
    }
}