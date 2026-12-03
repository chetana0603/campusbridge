/**
 * SlotAttendanceService - the teacher's one-screen attendance: pick section + date + class-hour slot, tick the absentees.
 * 1. The university runs 8 fixed class hours a day (slot 1 = 09:00 ... slot 8 = 17:00, 50 minutes each, lunch 13:00-14:00).
 * 2. Only the teacher assigned to the section (or the Registrar) can take it; the class session and a free room are found automatically.
 * 3. Everyone is marked Present, then the ticked students are changed to Absent in one go (no one-by-one clicking).
 * 4. A student pushed under 75% is emailed once. Taking the same slot again changes nothing.
 */
public with sharing class SlotAttendanceService {

    public static final Integer SLOT_MINUTES = 50;
    private static final List<Time> STARTS = new List<Time>{
        Time.newInstance(9, 0, 0, 0), Time.newInstance(10, 0, 0, 0), Time.newInstance(11, 0, 0, 0), Time.newInstance(12, 0, 0, 0),
        Time.newInstance(14, 0, 0, 0), Time.newInstance(15, 0, 0, 0), Time.newInstance(16, 0, 0, 0), Time.newInstance(17, 0, 0, 0)};

    public static String slotLabel(Integer slotNo) {
        Time t = STARTS[slotNo - 1];
        Datetime s = Datetime.newInstance(Date.today(), t);
        return 'Slot ' + slotNo + ' (' + s.format('HH:mm') + '-' + s.addMinutes(SLOT_MINUTES).format('HH:mm') + ')';
    }

    public static String takeBySlot(Id offeringId, Date classDate, Integer slotNo, List<Id> absentRegIds) {
        if (offeringId == null) { throw new AttendanceService.AttendanceException('Please choose your course section.'); }
        if (classDate == null) { throw new AttendanceService.AttendanceException('Please choose the class date.'); }
        if (slotNo == null || slotNo < 1 || slotNo > STARTS.size()) { throw new AttendanceService.AttendanceException('Please choose a class hour from 1 to ' + STARTS.size() + '.'); }
        if (classDate > Date.today()) { throw new AttendanceService.AttendanceException('That date is in the future. Attendance can only be taken for classes that have started.'); }

        List<Course_Offering__c> offs = [SELECT Id, Campus__c, Instructor__c, Course__r.Name, Section_Code__c FROM Course_Offering__c WHERE Id = :offeringId];
        if (offs.isEmpty()) { throw new AttendanceService.AttendanceException('Course section not found.'); }
        Course_Offering__c off = offs[0];
        if (off.Instructor__c == null) { throw new AttendanceService.AttendanceException('No teacher is assigned to ' + off.Course__r.Name + ' ' + off.Section_Code__c + ' yet. The HOD must assign one first.'); }
        if (off.Instructor__c != UserInfo.getUserId() && !isRegistrar()) {
            throw new AttendanceService.AttendanceException('Only the teacher assigned to ' + off.Course__r.Name + ' ' + off.Section_Code__c + ' can take its attendance.');
        }

        Datetime startsAt = Datetime.newInstance(classDate, STARTS[slotNo - 1]);
        Datetime endsAt = startsAt.addMinutes(SLOT_MINUTES);
        String key = offeringId + '|' + startsAt.getTime();
        List<Class_Session__c> found = [SELECT Id, Status__c FROM Class_Session__c WHERE Session_Key__c = :key];
        if (found.isEmpty()) {
            AttendanceService.schedule(offeringId, pickRoom(off, startsAt, endsAt), startsAt, endsAt);
            found = [SELECT Id, Status__c FROM Class_Session__c WHERE Session_Key__c = :key];
        }
        Class_Session__c session = found[0];
        String what = off.Course__r.Name + ' ' + off.Section_Code__c + ', ' + startsAt.format('dd MMM yyyy') + ', ' + slotLabel(slotNo);
        if (session.Status__c == 'Held') { return 'Attendance for ' + what + ' was already taken, so nothing was changed. To correct one student use Mark Attendance.'; }

        AttendanceService.takeAttendance(session.Id);       // everyone Present, session Held

        List<Id> absentees = absentRegIds == null ? new List<Id>() : absentRegIds;
        List<Attendance_Record__c> flip = [SELECT Id, Registration__c FROM Attendance_Record__c WHERE Session__c = :session.Id AND Registration__c IN :absentees];
        for (Attendance_Record__c a : flip) { a.Status__c = 'Absent'; a.Correction_Reason__c = 'Absent at roll call'; }
        update flip;
        Integer warned = warnLowAttendance(flip);
        Integer total = [SELECT COUNT() FROM Attendance_Record__c WHERE Session__c = :session.Id];
        return 'Attendance saved for ' + what + ': ' + (total - flip.size()) + ' present, ' + flip.size() + ' absent.'
            + (warned > 0 ? ' ' + warned + ' student(s) fell under ' + AttendanceService.MIN_PERCENT + '% and were emailed.' : '');
    }

    /** The smallest free room on the section's campus that seats everyone. */
    private static Id pickRoom(Course_Offering__c off, Datetime startsAt, Datetime endsAt) {
        Integer students = [SELECT COUNT() FROM Course_Registration__c WHERE Offering__c = :off.Id AND Status__c = 'Confirmed'];
        List<Room__c> rooms = [SELECT Id FROM Room__c WHERE Campus__c = :off.Campus__c AND Capacity__c >= :students ORDER BY Capacity__c ASC, Code__c ASC];
        if (rooms.isEmpty()) { throw new AttendanceService.AttendanceException('No room on this campus seats ' + students + ' students.'); }
        Set<Id> busy = new Set<Id>();
        for (Class_Session__c c : [SELECT Room__c FROM Class_Session__c WHERE Room__c IN :rooms AND Status__c != 'Cancelled' AND Starts_At__c < :endsAt AND Ends_At__c > :startsAt]) { busy.add(c.Room__c); }
        for (Room__c r : rooms) { if (!busy.contains(r.Id)) { return r.Id; } }
        throw new AttendanceService.AttendanceException('Every suitable room is booked at that time.');
    }

    private static Boolean isRegistrar() {
        try { return [SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :UserInfo.getUserId() AND PermissionSet.Name = 'CB_Registrar'] > 0; }
        catch (Exception e) { return false; }
    }

    /** One email per student who is now under the minimum (same dedup key as single corrections, so nobody is emailed twice). */
    private static Integer warnLowAttendance(List<Attendance_Record__c> changed) {
        if (changed.isEmpty()) { return 0; }
        Set<Id> regIds = new Set<Id>();
        for (Attendance_Record__c a : changed) { regIds.add(a.Registration__c); }
        Map<Id, Integer> held = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT Registration__c r, COUNT(Id) n FROM Attendance_Record__c WHERE Registration__c IN :regIds AND Session__r.Status__c = 'Held' GROUP BY Registration__c]) { held.put((Id) ar.get('r'), (Integer) ar.get('n')); }
        Map<Id, Integer> attended = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT Registration__c r, COUNT(Id) n FROM Attendance_Record__c WHERE Registration__c IN :regIds AND Session__r.Status__c = 'Held' AND Status__c IN ('Present', 'Excused') GROUP BY Registration__c]) { attended.put((Id) ar.get('r'), (Integer) ar.get('n')); }
        Integer warned = 0;
        for (Course_Registration__c reg : [SELECT Id, Offering__r.Course__r.Name, Semester_Enrollment__r.Program_Enrollment__r.Student__c, Semester_Enrollment__r.Program_Enrollment__r.Student__r.Email,
                Semester_Enrollment__r.Program_Enrollment__r.Student__r.FirstName FROM Course_Registration__c WHERE Id IN :regIds]) {
            Integer h = held.containsKey(reg.Id) ? held.get(reg.Id) : 0;
            Integer a = attended.containsKey(reg.Id) ? attended.get(reg.Id) : 0;
            if (h == 0) { continue; }
            Decimal pct = (Decimal.valueOf(a) * 100 / h).setScale(1, RoundingMode.HALF_UP);
            Contact st = reg.Semester_Enrollment__r.Program_Enrollment__r.Student__r;
            if (pct < AttendanceService.MIN_PERCENT && st.Email != null) {
                NotificationService.queueOne(new NotificationService.Request('Attendance', st.Id, st.Email, 'Low attendance in ' + reg.Offering__r.Course__r.Name,
                    'Hello ' + st.FirstName + ',\n\nYour attendance in ' + reg.Offering__r.Course__r.Name + ' is ' + pct + '%. This is below the recommended ' + AttendanceService.MIN_PERCENT +
                    '% attendance level. Please improve your attendance. Exam eligibility is not affected.',
                    'ATT|' + reg.Id + '|LOW'));
                warned++;
            }
        }
        return warned;
    }
}