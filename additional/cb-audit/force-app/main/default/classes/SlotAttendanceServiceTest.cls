/** SlotAttendanceServiceTest - slot-based attendance: automatic session and room, bulk absentees, repeat safety, teacher-only access, the 75% email. */
@IsTest
private class SlotAttendanceServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Slot Campus', Code__c = 'SC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Slot Dept', Code__c = 'SD', Active__c = true, Course_Code_Prefix__c = 'TS');
        insert dept;
        Program__c prog = new Program__c(Name = 'Slot Program', Code__c = 'SP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Slot Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'SP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Slot Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'SLT-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;
        Course__c course = new Course__c(Name = 'Slot Maths', Department__c = dept.Id, Active__c = true, Code__c = 'SM101', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'SLT-A');
        insert course;
        Curriculum_Item__c item = new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = course.Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'A1-A', Slot_Type__c = 'Core', Item_Key__c = 'SLT|A1-A');
        insert item;
        Academic_Term__c term = new Academic_Term__c(Name = 'Slot Term', Academic_Year__c = '2026-27', Code__c = 'ST1',
            Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1');
        insert term;
        Course_Offering__c off = new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = course.Id, Instructor__c = UserInfo.getUserId(), Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'SLT|A');
        insert off;
        insert new List<Room__c>{
            new Room__c(Code__c = 'BIG-1', Capacity__c = 30, Campus__c = campus.Id, Room_Key__c = 'SLT|BIG'),
            new Room__c(Code__c = 'TINY-1', Capacity__c = 1, Campus__c = campus.Id, Room_Key__c = 'SLT|TINY')};
        List<Contact> students = new List<Contact>{
            new Contact(FirstName = 'Ann', LastName = 'Present', Email = 'ann.slt@example.com'),
            new Contact(FirstName = 'Ben', LastName = 'Absent', Email = 'ben.slt@example.com')};
        insert students;
        for (Integer i = 0; i < 2; i++) {
            Program_Enrollment__c pe = new Program_Enrollment__c(Student__c = students[i].Id, Intake__c = intake.Id, Starts_On__c = Date.newInstance(2026, 8, 1),
                Ends_On__c = Date.newInstance(2030, 8, 1), Status__c = 'Active', Enrollment_type__c = 'Primary', Origin_Key__c = 'SLTTEST|' + i);
            insert pe;
            Semester_Enrollment__c se = new Semester_Enrollment__c(Program_Enrollment__c = pe.Id, Semester_No__c = 1, Term__c = term.Id, Status__c = 'Registered', Enrollment_Key__c = pe.Id + '|1');
            insert se;
            insert new Course_Registration__c(Semester_Enrollment__c = se.Id, Curriculum_Item__c = item.Id, Offering__c = off.Id, Credits__c = 4, Status__c = 'Confirmed', Open_Key__c = pe.Id + '|' + item.Id);
        }
    }


    private static Id offering() { return [SELECT Id FROM Course_Offering__c].Id; }
    private static Id reg(String last) { return [SELECT Id FROM Course_Registration__c WHERE Semester_Enrollment__r.Program_Enrollment__r.Student__r.LastName = :last].Id; }

    @IsTest
    static void everyoneIsPresentExceptTheTickedAbsentees() {
        String msg = SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(-3), 2, new List<Id>{ reg('Absent') });
        System.assert(msg.contains('1 present, 1 absent'), msg);
        System.assertEquals('Absent', [SELECT Status__c FROM Attendance_Record__c WHERE Registration__c = :reg('Absent')].Status__c);
        System.assertEquals('Present', [SELECT Status__c FROM Attendance_Record__c WHERE Registration__c = :reg('Present')].Status__c);
        System.assertEquals('Held', [SELECT Status__c FROM Class_Session__c].Status__c);
    }

    @IsTest
    static void takingTheSameSlotTwiceChangesNothing() {
        SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(-3), 2, new List<Id>{ reg('Absent') });
        String again = SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(-3), 2, new List<Id>());
        System.assert(again.contains('already taken'), again);
        System.assertEquals('Absent', [SELECT Status__c FROM Attendance_Record__c WHERE Registration__c = :reg('Absent')].Status__c, 'the second call must not undo the absence');
        System.assertEquals(1, [SELECT COUNT() FROM Class_Session__c]);
    }

    @IsTest
    static void twoSlotsOnTheSameDayAreTwoClasses() {
        SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(-3), 1, null);
        SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(-3), 2, null);
        System.assertEquals(2, [SELECT COUNT() FROM Class_Session__c]);
    }

    @IsTest
    static void futureDatesAndBadSlotsAreRefused() {
        Boolean a = false; Boolean b = false;
        try { SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(2), 1, null); } catch (AttendanceService.AttendanceException e) { a = e.getMessage().contains('future'); }
        try { SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(-1), 9, null); } catch (AttendanceService.AttendanceException e) { b = e.getMessage().contains('class hour'); }
        System.assert(a && b);
    }

    @IsTest
    static void onlyTheAssignedTeacherCanTakeIt() {
        Id other = [SELECT Id FROM User WHERE IsActive = true AND Id != :UserInfo.getUserId() LIMIT 1].Id;
        update new Course_Offering__c(Id = offering(), Instructor__c = other);
        Boolean refused = false;
        try { SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(-1), 1, null); } catch (AttendanceService.AttendanceException e) { refused = e.getMessage().contains('Only the teacher'); }
        System.assert(refused);
        update new Course_Offering__c(Id = offering(), Instructor__c = null);
        try { SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(-1), 1, null); System.assert(false); } catch (AttendanceService.AttendanceException e) { System.assert(e.getMessage().contains('No teacher')); }
    }

    @IsTest
    static void fallingUnderSeventyFivePercentQueuesOneEmail() {
        for (Integer slot = 1; slot <= 2; slot++) { SlotAttendanceService.takeBySlot(offering(), Date.today().addDays(-5), slot, new List<Id>{ reg('Absent') }); }
        System.assertEquals(0, [SELECT COUNT() FROM Attendance_Record__c WHERE Registration__c = :reg('Absent') AND Status__c = 'Present']);
        System.assertEquals(1, [SELECT COUNT() FROM Notification_Work__c WHERE Event_Key__c LIKE 'ATT|%|LOW' AND Kind__c = 'Attendance']);
    }

    @IsTest
    static void slotLabelsShowTheTimes() {
        System.assertEquals('Slot 1 (09:00-09:50)', SlotAttendanceService.slotLabel(1));
        System.assertEquals('Slot 5 (14:00-14:50)', SlotAttendanceService.slotLabel(5));
    }
}