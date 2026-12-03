/**
 * AttendanceService - class sessions, rooms and attendance.
 * 1. schedule(): books a room for a course section. The room must be on the same campus, big enough for the confirmed students,
 *    and free (no other session overlaps it); the section also cannot be in two places at once.
 * 2. takeAttendance(): marks every confirmed student Present for a session that has started and closes it as Held; the teacher then flips only the absentees.
 * 3. markStatus(): changes one record (Present / Absent / Excused) and must say why; a student who drops under 75% is emailed once.
 * 4. percentFor(): (Present + Excused) / sessions held. ExamService uses it: under 75% means no regular exam hall ticket.
 * 5. Everything is repeat-safe: scheduling the same slot or taking attendance twice creates nothing new.
 */
public with sharing class AttendanceService {

    public class AttendanceException extends Exception {}
    public static final Decimal MIN_PERCENT = 75;

    public static String schedule(Id offeringId, Id roomId, Datetime startsAt, Datetime endsAt) {
        if (startsAt == null || endsAt == null || endsAt <= startsAt) { throw new AttendanceException('Give a start time and an end time that is after it.'); }
        List<Room__c> rooms = [SELECT Id FROM Room__c WHERE Id = :roomId FOR UPDATE];          // two people cannot take the same room at once
        if (rooms.isEmpty()) { throw new AttendanceException('Room not found.'); }
        Room__c room = [SELECT Id, Code__c, Capacity__c, Campus__c FROM Room__c WHERE Id = :roomId];
        List<Course_Offering__c> offs = [SELECT Id, Campus__c, Course__r.Name, Section_Code__c FROM Course_Offering__c WHERE Id = :offeringId];
        if (offs.isEmpty()) { throw new AttendanceException('Course section not found.'); }
        Course_Offering__c off = offs[0];

        String key = offeringId + '|' + startsAt.getTime();
        List<Class_Session__c> same = [SELECT Id FROM Class_Session__c WHERE Session_Key__c = :key];
        if (!same.isEmpty()) { return 'This class is already scheduled for that time.'; }
        if (room.Campus__c != off.Campus__c) { throw new AttendanceException('Room ' + room.Code__c + ' is on a different campus from this course section.'); }
        Integer students = [SELECT COUNT() FROM Course_Registration__c WHERE Offering__c = :offeringId AND Status__c = 'Confirmed'];
        if (students > room.Capacity__c) { throw new AttendanceException('Room ' + room.Code__c + ' seats ' + Integer.valueOf(room.Capacity__c) + ' but ' + students + ' students are registered.'); }
        List<Class_Session__c> roomClash = [SELECT Id FROM Class_Session__c WHERE Room__c = :roomId AND Status__c != 'Cancelled'
                                            AND Starts_At__c < :endsAt AND Ends_At__c > :startsAt LIMIT 1];
        if (!roomClash.isEmpty()) { throw new AttendanceException('Room ' + room.Code__c + ' is already booked at that time.'); }
        List<Class_Session__c> sectionClash = [SELECT Id FROM Class_Session__c WHERE Offering__c = :offeringId AND Status__c != 'Cancelled'
                                               AND Starts_At__c < :endsAt AND Ends_At__c > :startsAt LIMIT 1];
        if (!sectionClash.isEmpty()) { throw new AttendanceException('This course section already has a class at that time.'); }

        Class_Session__c s = new Class_Session__c(Offering__c = offeringId, Room__c = roomId, Starts_At__c = startsAt, Ends_At__c = endsAt,
                                                  Status__c = 'Scheduled', Session_Key__c = key);
        CBUtil.nameIfWritable(s, off.Course__r.Name + ' ' + off.Section_Code__c);
        insert s;
        return 'Class scheduled in room ' + room.Code__c + ' on ' + startsAt.format('dd MMM yyyy HH:mm') + '.';
    }

    public static String takeAttendance(Id sessionId) {
        List<Class_Session__c> rows = [SELECT Id, Status__c, Starts_At__c, Offering__c FROM Class_Session__c WHERE Id = :sessionId FOR UPDATE];
        if (rows.isEmpty()) { throw new AttendanceException('Class session not found.'); }
        Class_Session__c s = rows[0];
        if (s.Status__c == 'Cancelled') { throw new AttendanceException('This class was cancelled.'); }
        if (s.Starts_At__c > System.now()) { throw new AttendanceException('This class has not started yet.'); }
        Set<Id> have = new Set<Id>();
        for (Attendance_Record__c a : [SELECT Registration__c FROM Attendance_Record__c WHERE Session__c = :sessionId]) { have.add(a.Registration__c); }
        List<Attendance_Record__c> add = new List<Attendance_Record__c>();
        for (Course_Registration__c r : [SELECT Id FROM Course_Registration__c WHERE Offering__c = :s.Offering__c AND Status__c = 'Confirmed']) {
            if (have.contains(r.Id)) { continue; }
            add.add(new Attendance_Record__c(Session__c = sessionId, Registration__c = r.Id, Status__c = 'Present', Attendance_Key__c = sessionId + '|' + r.Id));
        }
        insert add;
        if (s.Status__c != 'Held') { update new Class_Session__c(Id = s.Id, Status__c = 'Held'); }
        return add.isEmpty() ? 'Attendance was already taken for this class.'
            : 'Attendance taken: ' + add.size() + ' students marked Present. Open the records and change anyone who was absent.';
    }

    public static String markStatus(Id recordId, String status, String reason) {
        if (status != 'Present' && status != 'Absent' && status != 'Excused') { throw new AttendanceException('Status must be Present, Absent or Excused.'); }
        if (String.isBlank(reason) || reason.trim().length() < 3) { throw new AttendanceException('Please give a reason for the change.'); }
        List<Attendance_Record__c> rows = [SELECT Id, Status__c, Registration__c FROM Attendance_Record__c WHERE Id = :recordId FOR UPDATE];
        if (rows.isEmpty()) { throw new AttendanceException('Attendance record not found.'); }
        Attendance_Record__c a = rows[0];
        if (a.Status__c == status) { return 'It is already marked ' + status + '.'; }
        update new Attendance_Record__c(Id = a.Id, Status__c = status, Correction_Reason__c = reason.trim().left(255));
        Decimal pct = percentFor(a.Registration__c);
        String msg = 'Marked ' + status + '.' + (pct == null ? '' : ' Attendance is now ' + pct + '%.');
        if (pct != null && pct < MIN_PERCENT) {
            Course_Registration__c reg = [SELECT Id, Offering__r.Course__r.Name, Semester_Enrollment__r.Program_Enrollment__r.Student__c,
                       Semester_Enrollment__r.Program_Enrollment__r.Student__r.Email, Semester_Enrollment__r.Program_Enrollment__r.Student__r.FirstName
                FROM Course_Registration__c WHERE Id = :a.Registration__c];
            Contact st = reg.Semester_Enrollment__r.Program_Enrollment__r.Student__r;
            if (st.Email != null) {
                NotificationService.queueOne(new NotificationService.Request('Attendance', st.Id, st.Email,
                    'Low attendance in ' + reg.Offering__r.Course__r.Name,
                    'Hello ' + st.FirstName + ',\n\nYour attendance in ' + reg.Offering__r.Course__r.Name + ' is ' + pct
                    + '%. This is below the recommended ' + MIN_PERCENT +
                    '% attendance level. Please improve your attendance. Exam eligibility is not affected.'
            }
            msg += ' Attendance is below ' + MIN_PERCENT +
                '%. A warning has been queued if the student has an email address. Exam booking remains allowed.';
        }
        return msg;
    }

    /** Attendance percentage for one course registration, or null when no class has been held yet. */
    public static Decimal percentFor(Id courseRegId) {
        Integer total = [SELECT COUNT() FROM Attendance_Record__c WHERE Registration__c = :courseRegId AND Session__r.Status__c = 'Held'];
        if (total == 0) { return null; }
        Integer attended = [SELECT COUNT() FROM Attendance_Record__c WHERE Registration__c = :courseRegId AND Session__r.Status__c = 'Held'
                            AND Status__c IN ('Present', 'Excused')];
        return (Decimal.valueOf(attended) * 100 / total).setScale(1, RoundingMode.HALF_UP);
    }
}