/** SectionServiceTest - class sections and roll numbers: even split, alphabetical rolls, repeat safety, and registration into the student's own section. */
@IsTest
private class SectionServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Sec Campus', Code__c = 'XC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Sec Dept', Code__c = 'XD', Active__c = true, Course_Code_Prefix__c = 'TS');
        insert dept;
        Program__c prog = new Program__c(Name = 'Sec Program', Code__c = 'XP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Sec Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'XP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Sec Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'SEC-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;
        Course__c course = new Course__c(Name = 'Sec Maths', Department__c = dept.Id, Active__c = true, Code__c = 'XM101', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'SEC-A');
        insert course;
        Curriculum_Item__c item = new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = course.Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'A1-A', Slot_Type__c = 'Core', Item_Key__c = 'SEC|A1-A');
        insert item;
        Academic_Term__c term = new Academic_Term__c(Name = 'Sec Term', Academic_Year__c = '2026-27', Code__c = 'XT1',
            Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1');
        insert term;
        Course_Offering__c off = new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = course.Id, Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'SEC|A');
        insert off;
        List<Contact> students = new List<Contact>();
        for (String ln : new List<String>{'Zed', 'Adams', 'Moore', 'Baker', 'Young', 'Clark', 'Lewis'}) { students.add(new Contact(FirstName = 'S', LastName = ln, Email = ln.toLowerCase() + '.sec@example.com')); }
        insert students;
        List<Program_Enrollment__c> pes = new List<Program_Enrollment__c>();
        for (Integer i = 0; i < students.size(); i++) {
            pes.add(new Program_Enrollment__c(Student__c = students[i].Id, Intake__c = intake.Id, Starts_On__c = Date.newInstance(2026, 8, 1), Ends_On__c = Date.newInstance(2030, 8, 1),
                Status__c = 'Active', Enrollment_type__c = 'Primary', Origin_Key__c = 'SECTEST|' + i));
        }
        insert pes;
    }

    private static Id intake() { return [SELECT Id FROM Program_Intake__c LIMIT 1].Id; }

    @IsTest
    static void studentsAreSplitEvenlyAndRolledInAlphabeticalOrder() {
        String msg = SectionService.assign(intake(), 3);
        System.assertEquals('Sections assigned: A (3), B (2), C (2).', msg);
        List<Program_Enrollment__c> rows = [SELECT Class_Section__c, Roll_No__c, Student__r.LastName FROM Program_Enrollment__c ORDER BY Class_Section__c, Roll_No__c];
        System.assertEquals('Adams', rows[0].Student__r.LastName);
        System.assertEquals('A', rows[0].Class_Section__c);
        System.assertEquals(1, rows[0].Roll_No__c);
        System.assertEquals('Clark', rows[2].Student__r.LastName, 'third alphabetically is still in section A');
        System.assertEquals(3, rows[2].Roll_No__c);
        System.assertEquals('B', rows[3].Class_Section__c);
        System.assertEquals(1, rows[3].Roll_No__c, 'roll numbers restart in every section');
        System.assertEquals('Zed', rows[6].Student__r.LastName);
        System.assertEquals('C', rows[6].Class_Section__c);
    }

    @IsTest
    static void runningItTwiceChangesNothing() {
        SectionService.assign(intake(), 3);
        String again = SectionService.assign(intake(), 2);
        System.assert(again.contains('already assigned'), again);
        System.assertEquals(3, [SELECT COUNT() FROM Program_Enrollment__c WHERE Class_Section__c = 'A']);
    }

    @IsTest
    static void aSmallIntakeIsOneSection() {
        System.assertEquals('Sections assigned: A (7).', SectionService.assign(intake(), SectionService.DEFAULT_SIZE));
    }

    @IsTest
    static void aStudentIsRegisteredInTheirOwnSectionsCourses() {
        Course__c course = [SELECT Id FROM Course__c LIMIT 1];
        Course_Offering__c a = [SELECT Id, Campus__c, Term__c FROM Course_Offering__c LIMIT 1];
        insert new Course_Offering__c(Campus__c = a.Campus__c, Capacity__c = 5, Course__c = course.Id, Section_Code__c = 'B', Term__c = a.Term__c, Status__c = 'Published', Offering_Key__c = 'SEC|B');
        SectionService.assign(intake(), 3);       // A(3) B(2) C(2)
        Program_Enrollment__c inB = [SELECT Id FROM Program_Enrollment__c WHERE Class_Section__c = 'B' ORDER BY Roll_No__c LIMIT 1];
        SemesterService.start(inB.Id, a.Term__c);
        Semester_Enrollment__c se = [SELECT Section_Code__c, Roll_No__c FROM Semester_Enrollment__c WHERE Program_Enrollment__c = :inB.Id];
        System.assertEquals('B', se.Section_Code__c);
        System.assertEquals(1, se.Roll_No__c);
		Course_Registration__c reg = [SELECT Offering__r.Section_Code__c FROM Course_Registration__c WHERE Semester_Enrollment__r.Program_Enrollment__c = :inB.Id LIMIT 1];
		System.assertEquals('B', reg.Offering__r.Section_Code__c);
    }
}