/** AttendanceServiceTest - room booking, taking attendance, corrections, 75% attendance warnings and exam booking eligibility. */
@IsTest
private class AttendanceServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Att Campus', Code__c = 'AC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Att Dept', Code__c = 'AD', Active__c = true, Course_Code_Prefix__c = 'TS');
        insert dept;
        Program__c prog = new Program__c(Name = 'Att Program', Code__c = 'AP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Att Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'AP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Att Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'ATT-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;
        Course__c course = new Course__c(Name = 'Att Maths', Department__c = dept.Id, Active__c = true, Code__c = 'AM101', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'ATT-A');
        insert course;
        Curriculum_Item__c item = new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = course.Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'A1-A', Slot_Type__c = 'Core', Item_Key__c = 'ATT|A1-A');
        insert item;
        Academic_Term__c term = new Academic_Term__c(Name = 'Att Term', Academic_Year__c = '2026-27', Code__c = 'AT1',
            Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1');
        insert term;
        Course_Offering__c off = new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = course.Id, Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'ATT|A');
        insert off;
        insert new List<Room__c>{
            new Room__c(Code__c = 'BIG-1', Capacity__c = 30, Campus__c = campus.Id, Room_Key__c = 'ATT|BIG'),
            new Room__c(Code__c = 'TINY-1', Capacity__c = 1, Campus__c = campus.Id, Room_Key__c = 'ATT|TINY')};
        List<Contact> students = new List<Contact>{
            new Contact(FirstName = 'Ann', LastName = 'Present', Email = 'ann.att@example.com'),
            new Contact(FirstName = 'Ben', LastName = 'Absent', Email = 'ben.att@example.com')};
        insert students;
        for (Integer i = 0; i < 2; i++) {
            Program_Enrollment__c pe = new Program_Enrollment__c(Student__c = students[i].Id, Intake__c = intake.Id, Starts_On__c = Date.newInstance(2026, 8, 1),
                Ends_On__c = Date.newInstance(2030, 8, 1), Status__c = 'Active', Enrollment_type__c = 'Primary', Origin_Key__c = 'ATTTEST|' + i);
            insert pe;
            Semester_Enrollment__c se = new Semester_Enrollment__c(Program_Enrollment__c = pe.Id, Semester_No__c = 1, Term__c = term.Id, Status__c = 'Registered', Enrollment_Key__c = pe.Id + '|1');
            insert se;
            insert new Course_Registration__c(Semester_Enrollment__c = se.Id, Curriculum_Item__c = item.Id, Offering__c = off.Id, Credits__c = 4, Status__c = 'Confirmed', Open_Key__c = pe.Id + '|' + item.Id);
        }
    }

    private static Id offering() { return [SELECT Id FROM Course_Offering__c].Id; }
    private static Id room(String code) { return [SELECT Id FROM Room__c WHERE Code__c = :code].Id; }
    private static Id reg(String last) { return [SELECT Id FROM Course_Registration__c WHERE Semester_Enrollment__r.Program_Enrollment__r.Student__r.LastName = :last].Id; }

    /** Four held classes in the past; Ben is marked absent in two of them. */
    private static void fourClasses() {
        Datetime t = System.now().addDays(-10);
        for (Integer i = 0; i < 4; i++) {
            AttendanceService.schedule(offering(), room('BIG-1'), t.addDays(i), t.addDays(i).addHours(1));
        }
        for (Class_Session__c s : [SELECT Id FROM Class_Session__c ORDER BY Starts_At__c]) { AttendanceService.takeAttendance(s.Id); }
    }

    @IsTest
    static void schedulingTwiceCreatesOneSession() {
        Datetime t = System.now().addDays(3);
        String a = AttendanceService.schedule(offering(), room('BIG-1'), t, t.addHours(1));
        String b = AttendanceService.schedule(offering(), room('BIG-1'), t, t.addHours(1));
        System.assert(a.contains('BIG-1'), a);
        System.assert(b.contains('already scheduled'), b);
        System.assertEquals(1, [SELECT COUNT() FROM Class_Session__c]);
    }

    @IsTest
    static void aRoomCannotBeBookedTwiceAtTheSameTime() {
        Datetime t = System.now().addDays(3);
        AttendanceService.schedule(offering(), room('BIG-1'), t, t.addHours(2));
        Boolean refused = false;
        try { AttendanceService.schedule(offering(), room('BIG-1'), t.addHours(1), t.addHours(3)); }
        catch (AttendanceService.AttendanceException e) { refused = e.getMessage().contains('already'); }
        System.assert(refused);
    }

    @IsTest
    static void aRoomThatIsTooSmallIsRefused() {
        Datetime t = System.now().addDays(3);
        Boolean refused = false;
        try { AttendanceService.schedule(offering(), room('TINY-1'), t, t.addHours(1)); }
        catch (AttendanceService.AttendanceException e) { refused = e.getMessage().contains('seats'); }
        System.assert(refused);
    }

    @IsTest
    static void takingAttendanceMarksEveryoneOnceAndClosesTheClass() {
        Datetime t = System.now().addDays(-1);
        AttendanceService.schedule(offering(), room('BIG-1'), t, t.addHours(1));
        Id sid = [SELECT Id FROM Class_Session__c].Id;
        String a = AttendanceService.takeAttendance(sid);
        String b = AttendanceService.takeAttendance(sid);
        System.assert(a.contains('2 students'), a);
        System.assert(b.contains('already'), b);
        System.assertEquals(2, [SELECT COUNT() FROM Attendance_Record__c WHERE Status__c = 'Present']);
        System.assertEquals('Held', [SELECT Status__c FROM Class_Session__c].Status__c);
    }

    @IsTest
    static void aFutureClassCannotHaveAttendanceTaken() {
        Datetime t = System.now().addDays(2);
        AttendanceService.schedule(offering(), room('BIG-1'), t, t.addHours(1));
        Boolean refused = false;
        try { AttendanceService.takeAttendance([SELECT Id FROM Class_Session__c].Id); } catch (AttendanceService.AttendanceException e) { refused = e.getMessage().contains('not started'); }
        System.assert(refused);
    }

    @IsTest
    static void absenceCorrectionsNeedAReasonAndDriveThePercentage() {
        fourClasses();
        System.assertEquals(100, AttendanceService.percentFor(reg('Absent')));
        List<Attendance_Record__c> ben = [SELECT Id FROM Attendance_Record__c WHERE Registration__c = :reg('Absent') ORDER BY Session__r.Starts_At__c LIMIT 2];
        Boolean needsReason = false;
        try { AttendanceService.markStatus(ben[0].Id, 'Absent', ''); } catch (AttendanceService.AttendanceException e) { needsReason = e.getMessage().contains('reason'); }
        System.assert(needsReason);
        AttendanceService.markStatus(ben[0].Id, 'Absent', 'Not in class');
        String msg = AttendanceService.markStatus(ben[1].Id, 'Absent', 'Not in class');
        System.assertEquals(50, AttendanceService.percentFor(reg('Absent')));
        System.assert(msg.contains('under 75'), msg);
        System.assertEquals(100, AttendanceService.percentFor(reg('Present')));
    }

    @IsTest
    static void lowAttendanceWarnsButAllowsRegularExam() {
        fourClasses();
        for (Attendance_Record__c a : [SELECT Id FROM Attendance_Record__c WHERE Registration__c = :reg('Absent') LIMIT 2]) {
            AttendanceService.markStatus(a.Id, 'Absent', 'Not in class');
        }
        Course_Offering__c off = [SELECT Course__c, Term__c FROM Course_Offering__c];
        Exam_Sitting__c sit = new Exam_Sitting__c(Capacity__c = 10, Course__c = off.Course__c, Term__c = off.Term__c, Starts_At__c = System.now().addDays(5),
            Ends_At__c = System.now().addDays(5).addHours(3), Status__c = 'Open', Exam_Type__c = 'Regular', Raw_Max__c = 100);
        insert sit;
        System.assertEquals(50, AttendanceService.percentFor(reg('Absent')));
        String lowAttendanceBooking = ExamService.book(reg('Absent'), sit.Id);
        String goodAttendanceBooking = ExamService.book(reg('Present'), sit.Id);
        System.assert(lowAttendanceBooking.startsWith('Booked. Hall ticket'), lowAttendanceBooking);
        System.assert(goodAttendanceBooking.startsWith('Booked. Hall ticket'), goodAttendanceBooking);
        System.assertEquals(2, [SELECT COUNT() FROM Exam_Registration__c
            WHERE Sitting__c = :sit.Id AND Status__c = 'Registered']);
    }

    @IsTest
    static void theButtonActionsReturnMessages() {
        Datetime t = System.now().addDays(-1);
        AttendanceActions.Req r = new AttendanceActions.Req();
        r.offeringId = offering(); r.roomId = room('BIG-1'); r.startsAt = t; r.endsAt = t.addHours(1);
        System.assertEquals(true, AttendanceActions.schedule(new List<AttendanceActions.Req>{r})[0].success);
        AttendanceActions.Req q = new AttendanceActions.Req();
        q.sessionId = [SELECT Id FROM Class_Session__c].Id;
        System.assertEquals(true, AttendanceTakeAction.take(new List<AttendanceActions.Req>{q})[0].success);
        AttendanceActions.Req m = new AttendanceActions.Req();
        m.recordId = [SELECT Id FROM Attendance_Record__c LIMIT 1].Id; m.status = 'Excused'; m.reason = 'Medical leave';
        System.assertEquals(true, AttendanceMarkAction.mark(new List<AttendanceActions.Req>{m})[0].success);
    }
}