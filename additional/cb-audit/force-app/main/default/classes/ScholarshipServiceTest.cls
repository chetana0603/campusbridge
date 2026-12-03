/** ScholarshipServiceTest - ranking, tiers, repeat runs, revisions, and the discount on the next semester's fee. */
@IsTest
private class ScholarshipServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Sch Campus', Code__c = 'SC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Sch Dept', Code__c = 'SD', Active__c = true);
        insert dept;
        Program__c prog = new Program__c(Name = 'Sch Program', Code__c = 'SP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Sch Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'SP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Sch Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'SCH-2026', Capacity__c = 20, Status__c = 'Open');
        insert intake;
        Academic_Term__c term = new Academic_Term__c(Name = 'Sch Term', Academic_Year__c = '2026-27', Code__c = 'ST1',
            Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1');
        insert term;
        List<Contact> students = new List<Contact>();
        for (Integer i = 1; i <= 10; i++) { students.add(new Contact(FirstName = 'Sch', LastName = 'S' + i, Email = 'sch' + i + '@example.com')); }
        insert students;
        List<Program_Enrollment__c> pes = new List<Program_Enrollment__c>();
        for (Integer i = 0; i < 10; i++) {
            pes.add(new Program_Enrollment__c(Student__c = students[i].Id, Intake__c = intake.Id, Starts_On__c = Date.newInstance(2026, 8, 1),
                Ends_On__c = Date.newInstance(2030, 8, 1), Status__c = 'Active', Enrollment_type__c = 'Primary', Origin_Key__c = 'SCHTEST|' + i));
        }
        insert pes;
        List<Semester_Enrollment__c> ses = new List<Semester_Enrollment__c>();
        for (Integer i = 0; i < 10; i++) {   // student 1 has the highest SGPA (9.9), student 10 the lowest (9.0)
            ses.add(new Semester_Enrollment__c(Program_Enrollment__c = pes[i].Id, Semester_No__c = 1, Term__c = term.Id, Status__c = 'Results Published',
                SGPA__c = 9.9 - i * 0.1, Enrollment_Key__c = pes[i].Id + '|1'));
        }
        insert ses;
        // student 1 and 2 have already started semester 2 and have an open fee
        Semester_Enrollment__c s2a = new Semester_Enrollment__c(Program_Enrollment__c = pes[0].Id, Semester_No__c = 2, Term__c = term.Id, Status__c = 'Registered', Enrollment_Key__c = pes[0].Id + '|2');
        Semester_Enrollment__c s2b = new Semester_Enrollment__c(Program_Enrollment__c = pes[1].Id, Semester_No__c = 2, Term__c = term.Id, Status__c = 'Registered', Enrollment_Key__c = pes[1].Id + '|2');
        insert new List<Semester_Enrollment__c>{s2a, s2b};
        insert new List<Student_Charge__c>{
            new Student_Charge__c(Student__c = students[0].Id, Category__c = 'Tuition', Semester_Enrollment__c = s2a.Id, Gross_Amount__c = 1000, Discount_Amount__c = 0,
                Due_Date__c = Date.today().addDays(10), Status__c = 'Open', Charge_Key__c = 'SEM|' + s2a.Id),
            new Student_Charge__c(Student__c = students[1].Id, Category__c = 'Tuition', Semester_Enrollment__c = s2b.Id, Gross_Amount__c = 1000, Discount_Amount__c = 0,
                Due_Date__c = Date.today().addDays(10), Status__c = 'Open', Charge_Key__c = 'SEM|' + s2b.Id)};
    }

    private static Id intake() { return [SELECT Id FROM Program_Intake__c WHERE Intake_Code__c = 'SCH-2026'].Id; }
    private static Id term() { return [SELECT Id FROM Academic_Term__c WHERE Code__c = 'ST1'].Id; }

    @IsTest
    static void topTierGetsSixtyAndNextTierFortyPercent() {
        String msg = ScholarshipService.run(intake(), term(), 1);
        System.assert(msg.contains('2 awards from 10 students'), msg);
        List<Scholarship_Award__c> a = [SELECT Rank__c, Rate_Percent__c, Semester_Enrollment__r.Program_Enrollment__r.Student__r.LastName FROM Scholarship_Award__c ORDER BY Rank__c];
        System.assertEquals(2, a.size());
        System.assertEquals(60, a[0].Rate_Percent__c);
        System.assertEquals('S1', a[0].Semester_Enrollment__r.Program_Enrollment__r.Student__r.LastName);
        System.assertEquals(40, a[1].Rate_Percent__c);
    }

    @IsTest
    static void existingNextSemesterFeesAreDiscountedAtOnce() {
        ScholarshipService.run(intake(), term(), 1);
        System.assertEquals(600, [SELECT Discount_Amount__c FROM Student_Charge__c WHERE Student__r.LastName = 'S1'].Discount_Amount__c);
        System.assertEquals(400, [SELECT Discount_Amount__c FROM Student_Charge__c WHERE Student__r.LastName = 'S2'].Discount_Amount__c);
        System.assertEquals(2, [SELECT COUNT() FROM Scholarship_Award__c WHERE Status__c = 'Applied']);
    }

    @IsTest
    static void runningTwiceWithTheSameResultsChangesNothing() {
        ScholarshipService.run(intake(), term(), 1);
        String again = ScholarshipService.run(intake(), term(), 1);
        System.assert(again.contains('already up to date'), again);
        System.assertEquals(1, [SELECT COUNT() FROM Scholarship_Run__c]);
        System.assertEquals(2, [SELECT COUNT() FROM Scholarship_Award__c]);
    }

    @IsTest
    static void changedResultsMakeANewRevision() {
        ScholarshipService.run(intake(), term(), 1);
        update new Semester_Enrollment__c(Id = [SELECT Id FROM Semester_Enrollment__c WHERE Program_Enrollment__r.Student__r.LastName = 'S10' AND Semester_No__c = 1].Id, SGPA__c = 9.95);
        String msg = ScholarshipService.run(intake(), term(), 1);
        System.assert(msg.contains('revision 2'), msg);
        System.assertEquals(1, [SELECT COUNT() FROM Scholarship_Run__c WHERE Status__c = 'Finalized']);
        System.assertEquals(1, [SELECT COUNT() FROM Scholarship_Run__c WHERE Status__c = 'Superseded']);
        System.assertEquals('S10', [SELECT Semester_Enrollment__r.Program_Enrollment__r.Student__r.LastName FROM Scholarship_Award__c WHERE Run__r.Status__c = 'Finalized' AND Rank__c = 1].Semester_Enrollment__r.Program_Enrollment__r.Student__r.LastName);
    }

    @IsTest
    static void noPublishedResultsIsRefused() {
        Boolean refused = false;
        try { ScholarshipService.run(intake(), term(), 5); } catch (ScholarshipService.ScholarshipException e) { refused = e.getMessage().contains('No published'); }
        System.assert(refused);
    }

    @IsTest
    static void theButtonActionReturnsAMessage() {
        ScholarshipRunAction.Req r = new ScholarshipRunAction.Req();
        r.intakeId = intake(); r.termId = term(); r.semesterNo = 1;
        List<ScholarshipRunAction.Res> res = ScholarshipRunAction.run(new List<ScholarshipRunAction.Req>{r});
        System.assertEquals(true, res[0].success, res[0].message);
    }
}