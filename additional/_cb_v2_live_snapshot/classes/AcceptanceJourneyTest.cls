/**
 * AcceptanceJourneyTest - walks ONE student through the whole university using the real services:
 * applicant -> offer -> accept -> enrolment -> roster closes (SRN, section, roll) -> semester registration
 * -> exam booking -> marking -> published results (SGPA/CGPA) -> repeat-safety.
 * Each step prints "CBACC PASS/FAIL <step>" in the debug log, and the test fails listing every broken step.
 * Run it: Developer Console -> Test -> New Run -> AcceptanceJourneyTest, then open the log and filter on CBACC.
 */
@IsTest
private class AcceptanceJourneyTest {

    private static List<String> failures = new List<String>();

    private static void check(String step, Boolean ok, String detail) {
        if (ok) { System.debug('CBACC PASS ' + step); }
        else { failures.add(step + ' :: ' + detail); System.debug('CBACC FAIL ' + step + ' :: ' + detail); }
    }

    @TestSetup
    static void journeyToSemesterStart() {
        // ---- data: one campus, one programme, 2 core courses, 1 pool with 1 seat, 2 applicants
        Campus__c campus = new Campus__c(Name = 'Acc Campus', Code__c = 'AC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Acc Dept', Code__c = 'AD', Active__c = true, Course_Code_Prefix__c = 'TS');
        insert dept;
        Program__c prog = new Program__c(Name = 'Acc Program', Code__c = 'AP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Acc Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'AP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Acc Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'ACC-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;
        Admission_Pool__c pool = new Admission_Pool__c(Program_Intake__c = intake.Id, Route_Code__c = 'GEN', Capacity__c = 1,
            Ranking_Direction__c = 'Higher First', Minimum_Eligible__c = 40, Maximum_Eligible__c = 100, Pool_Key__c = 'ACC-POOL');
        insert pool;
        List<Course__c> courses = new List<Course__c>{
            new Course__c(Name = 'Acc Maths', Department__c = dept.Id, Active__c = true, Code__c = 'AM101', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'ACC-A'),
            new Course__c(Name = 'Acc Physics', Department__c = dept.Id, Active__c = true, Code__c = 'AP102', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'ACC-B')};
        for (Course__c c : courses) { insert c; }
        insert new List<Curriculum_Item__c>{
            new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = courses[0].Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'A1-A', Slot_Type__c = 'Core', Item_Key__c = 'ACC|A1-A'),
            new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = courses[1].Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'A1-B', Slot_Type__c = 'Core', Item_Key__c = 'ACC|A1-B')};
        Academic_Term__c term = new Academic_Term__c(Name = 'Acc Term', Academic_Year__c = '2026-27', Code__c = 'AT1',
            Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1');
        insert term;
        insert new List<Course_Offering__c>{
            new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = courses[0].Id, Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'ACC|A'),
            new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = courses[1].Id, Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'ACC|B')};
        List<Contact> cs = new List<Contact>{
            new Contact(FirstName = 'Win', LastName = 'Ner', Email = 'accwin@example.com'),
            new Contact(FirstName = 'Run', LastName = 'Nerup', Email = 'accrun@example.com')};
        insert cs;
        List<Application__c> apps = new List<Application__c>();
        for (Integer i = 0; i < 2; i++) {
            apps.add(new Application__c(Pool__c = pool.Id, Applicant__c = cs[i].Id, Merit_Value__c = 90 - i * 10,
                Evidence_Verified__c = true, Status__c = 'Eligible', Submitted_At__c = System.now().addDays(-1 - i),
                Stage_Entered_At__c = System.now(), Application_Key__c = cs[i].Id + '-' + intake.Id));
        }
        insert apps;

        // ---- 1 admissions
        AdmissionService.allocate(pool.Id);
        Map<Id, String> st = new Map<Id, String>();
        for (Application__c a : [SELECT Id, Status__c FROM Application__c]) { st.put(a.Id, a.Status__c); }
        check('1a top merit gets the only seat', st.get(apps[0].Id) == 'Offered', st.get(apps[0].Id));
        check('1b runner-up is waitlisted', st.get(apps[1].Id) == 'Waitlisted', st.get(apps[1].Id));
        Admission_Offer__c offer = [SELECT Id FROM Admission_Offer__c WHERE Application__c = :apps[0].Id];
        String again = AdmissionService.allocate(pool.Id);
        check('1c allocating twice changes nothing', again.startsWith('Offered 0'), again);

        // ---- 2 accept + enrol
        AdmissionService.accept(offer.Id);
        Id peId = EnrollmentService.completeEnrollment(offer.Id);
        Id peAgain = EnrollmentService.completeEnrollment(offer.Id);
        check('2a enrolment created', peId != null, 'no enrollment id');
        check('2b enrolling twice gives the same enrolment', peId == peAgain, peId + ' vs ' + peAgain);
        check('2c exactly one enrolment', [SELECT COUNT() FROM Program_Enrollment__c] == 1, 'duplicates');

        // ---- 3 roster closes: SRN, PRN, section, roll
        Integer issued = EnrollmentService.finalizeRoster(intake.Id);
        Program_Enrollment__c pe = [SELECT SRN__c, Class_Section__c, Roll_No__c, Student__r.Personal_registration_no__c FROM Program_Enrollment__c WHERE Id = :peId];
        check('3a SRN issued', issued == 1 && String.isNotBlank(pe.SRN__c), 'issued ' + issued + ' srn ' + pe.SRN__c);
        check('3b PRN issued', String.isNotBlank(pe.Student__r.Personal_registration_no__c), 'blank PRN');
        check('3c section and roll number assigned', String.isNotBlank(pe.Class_Section__c) && pe.Roll_No__c != null, pe.Class_Section__c + ' / ' + pe.Roll_No__c);
        check('3d roster closing twice issues nothing new', EnrollmentService.finalizeRoster(intake.Id) == 0, 'SRNs re-issued');

        // ---- 4 semester registration
        String s1 = SemesterService.start(peId, term.Id);
        String s2 = SemesterService.start(peId, term.Id);
        check('4a semester registers 2 courses', s1.startsWith('Registered 2 courses'), s1);
        check('4b starting twice is harmless', s2.startsWith('Already started'), s2);
        List<Course_Registration__c> regs = [SELECT Id FROM Course_Registration__c];
        check('4c two confirmed registrations', regs.size() == 2, 'found ' + regs.size());

        // ---- 5 exam booking
        Datetime t0 = System.now().addDays(5);
        List<Exam_Sitting__c> sits = new List<Exam_Sitting__c>{
            new Exam_Sitting__c(Capacity__c = 10, Course__c = courses[0].Id, Term__c = term.Id, Starts_At__c = t0, Ends_At__c = t0.addHours(3), Status__c = 'Open', Exam_Type__c = 'Regular', Raw_Max__c = 100),
            new Exam_Sitting__c(Capacity__c = 11, Course__c = courses[1].Id, Term__c = term.Id, Starts_At__c = t0.addDays(1), Ends_At__c = t0.addDays(1).addHours(3), Status__c = 'Open', Exam_Type__c = 'Regular', Raw_Max__c = 100)};
        insert sits;
        Map<Id, Id> regByCourse = new Map<Id, Id>();
        for (Course_Registration__c r : [SELECT Id, Curriculum_Item__r.Course__c FROM Course_Registration__c]) { regByCourse.put(r.Curriculum_Item__r.Course__c, r.Id); }
        String b1 = ExamService.book(regByCourse.get(courses[0].Id), sits[0].Id);
        String b2 = ExamService.book(regByCourse.get(courses[1].Id), sits[1].Id);
        check('5a both exams booked', [SELECT COUNT() FROM Exam_Registration__c WHERE Status__c = 'Registered'] == 2, b1 + ' | ' + b2);
        Boolean dup = false;
        try { ExamService.book(regByCourse.get(courses[0].Id), sits[0].Id); } catch (Exception e) { dup = true; }
        Integer afterDup = [SELECT COUNT() FROM Exam_Registration__c];
        check('5b booking twice never creates a second booking', afterDup == 2, 'bookings ' + afterDup + ', threw ' + dup);

        System.assert(failures.isEmpty(), 'ACCEPTANCE SETUP FAILURES (steps 1-4): ' + String.join(failures, ' ;; '));
    }

    @IsTest
    static void examsAndResults() {
        // steps 1-4 (admissions, enrolment, roster, semester registration) ran in @TestSetup with their own limits
        Test.startTest();
        Contact winner = [SELECT Id FROM Contact WHERE Email = 'accwin@example.com'];
        List<Contact> cs = new List<Contact>{ winner };
        // ---- 6 exams happen, marking, results
        List<Exam_Sitting__c> sits = [SELECT Id, Capacity__c FROM Exam_Sitting__c ORDER BY Capacity__c];
        Id peId = [SELECT Id FROM Program_Enrollment__c LIMIT 1].Id;
        for (Exam_Sitting__c s : sits) { s.Starts_At__c = System.now().addDays(-2); s.Ends_At__c = System.now().addDays(-2).addHours(3); }
        update sits;
        String m1 = ResultService.openMarking(sits[0].Id);
        String m2 = ResultService.openMarking(sits[1].Id);
        check('6a result sheets opened', [SELECT COUNT() FROM Result_Attempt__c] == 2, m1 + ' | ' + m2);
        List<Result_Attempt__c> ras = [SELECT Id, Exam_Registration__r.Sitting__r.Capacity__c FROM Result_Attempt__c];
        for (Result_Attempt__c r : ras) {
            Decimal cap = r.Exam_Registration__r.Sitting__r.Capacity__c;
            r.Coursework_Points__c = cap == 10 ? 36 : 20;
            r.Exam_Raw_Score__c = cap == 10 ? 90 : 30;
        }
        update ras;
        ResultService.publish(sits[0].Id);
        ResultService.publish(sits[1].Id);
        Program_Enrollment__c after = [SELECT CGPA__c FROM Program_Enrollment__c WHERE Id = :peId];
        Semester_Enrollment__c se = [SELECT Status__c, SGPA__c FROM Semester_Enrollment__c];
        check('6b semester marked Results Published', se.Status__c == 'Results Published', se.Status__c);
        check('6c SGPA = 5.00 (one S, one F)', se.SGPA__c == 5.00, '' + se.SGPA__c);
        check('6d CGPA = 5.00', after.CGPA__c == 5.00, '' + after.CGPA__c);

        Test.stopTest();
        check('6e publishing twice changes nothing', ResultService.publish(sits[0].Id).startsWith('Nothing to publish'), 'republished');

        // ---- 7 the student summary the portal card shows
        StudentSummaryService.Summary sum = StudentSummaryService.forContact(cs[0].Id);
        check('7a student summary loads', sum != null, 'null summary');

        System.assert(failures.isEmpty(), 'ACCEPTANCE FAILURES: ' + String.join(failures, ' ;; '));
    }
}