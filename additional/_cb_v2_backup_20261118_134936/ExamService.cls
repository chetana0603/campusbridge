/**
 * ExamService - books and withdraws exam seats.
 * 1. book(): checks the sitting is Open, inside its booking window, for the right course, with a free seat and no clash with another exam.
 * 2. A Regular sitting needs a Confirmed course registration; a Supplementary sitting needs a published non-Pass result (a backlog).
 * 3. The hall ticket is issued automatically at booking (unique number per term) and the student is emailed.
 * 4. withdraw(): allowed until the withdrawal deadline; frees the seat, revokes the ticket, and the student can book again later.
 * 5. Both are repeat-safe: booking twice or withdrawing twice changes nothing the second time.
 */
public with sharing class ExamService {

    public class ExamException extends Exception {}

    public static String book(Id courseRegId, Id sittingId) {
        List<Exam_Sitting__c> sittings = [SELECT Id FROM Exam_Sitting__c WHERE Id = :sittingId FOR UPDATE];   // lock: two students cannot take the last seat
        if (sittings.isEmpty()) { throw new ExamException('Exam sitting not found.'); }
        Exam_Sitting__c sit = [SELECT Id, Name, Status__c, Course__c, Course__r.Name, Term__c, Capacity__c, Starts_At__c, Ends_At__c,
                                      Registration_Open__c, Registration_Close__c, Exam_Type__c FROM Exam_Sitting__c WHERE Id = :sittingId];
        List<Course_Registration__c> regs = [
            SELECT Id, Status__c, Offering__r.Course__c, Current_Result__r.Status__c, Current_Result__r.Outcome__c,
                   Semester_Enrollment__r.Program_Enrollment__c, Semester_Enrollment__r.Program_Enrollment__r.Intake__r.Curriculum__c, Semester_Enrollment__r.Program_Enrollment__r.Student__c,
                   Semester_Enrollment__r.Program_Enrollment__r.Student__r.Email, Semester_Enrollment__r.Program_Enrollment__r.Student__r.FirstName
            FROM Course_Registration__c WHERE Id = :courseRegId];
        if (regs.isEmpty()) { throw new ExamException('Course registration not found.'); }
        Course_Registration__c reg = regs[0];
        Datetime now = System.now();

        if (sit.Status__c != 'Open') { throw new ExamException('This exam is not open for booking (status: ' + sit.Status__c + ').'); }
        if (sit.Registration_Open__c != null && now < sit.Registration_Open__c) {
            throw new ExamException('Booking for this exam opens on ' + sit.Registration_Open__c.format() + '.');
        }
        if (sit.Registration_Close__c != null && now > sit.Registration_Close__c) {
            throw new ExamException('Booking for this exam closed on ' + sit.Registration_Close__c.format() + '.');
        }
        if (reg.Offering__r.Course__c != sit.Course__c) {
            throw new ExamException('This exam is for ' + sit.Course__r.Name + ', which is not the course on this registration.');
        }
        Boolean isBacklog = reg.Current_Result__r.Status__c == 'Published' && reg.Current_Result__r.Outcome__c != 'Pass';
        if (sit.Exam_Type__c == 'Supplementary') {
            if (!isBacklog) { throw new ExamException('Supplementary exams are only for courses with a failed result.'); }
        } else if (reg.Status__c != 'Confirmed') {
            throw new ExamException('Only a Confirmed course registration can book the regular exam (status: ' + reg.Status__c + ').');
        }

        if (sit.Exam_Type__c != 'Supplementary') {          // the 75% attendance rule applies to regular exams only
            Decimal pct = AttendanceService.percentFor(courseRegId);
            if (pct != null && pct < AttendanceService.MIN_PERCENT) {
                throw new ExamException('Attendance is ' + pct + '%, below the required ' + AttendanceService.MIN_PERCENT + '%, so the hall ticket cannot be issued.');
            }
        }

        String key = courseRegId + '|' + sittingId;
        List<Exam_Registration__c> same = [SELECT Id, Ticket_Number__c FROM Exam_Registration__c WHERE Booking_Key__c = :key AND Status__c = 'Registered'];
        if (!same.isEmpty()) { return 'Already booked. Hall ticket ' + same[0].Ticket_Number__c + '.'; }

        Decimal booked = [SELECT COUNT() FROM Exam_Registration__c WHERE Sitting__c = :sittingId AND Status__c = 'Registered'];
        if (booked >= sit.Capacity__c) { throw new ExamException('This exam is full (' + Integer.valueOf(sit.Capacity__c) + ' seats).'); }

        Id peId = reg.Semester_Enrollment__r.Program_Enrollment__c;
        List<Exam_Registration__c> clash = [
            SELECT Sitting__r.Name FROM Exam_Registration__c
            WHERE Status__c = 'Registered' AND Registration__r.Semester_Enrollment__r.Program_Enrollment__c = :peId
              AND Sitting__r.Starts_At__c < :sit.Ends_At__c AND Sitting__r.Ends_At__c > :sit.Starts_At__c LIMIT 1];
        if (!clash.isEmpty()) { throw new ExamException('Clashes with another exam you have booked (' + clash[0].Sitting__r.Name + ') at the same time.'); }

        Integer revision = [SELECT COUNT() FROM Exam_Registration__c WHERE Registration__c = :courseRegId AND Sitting__c = :sittingId] + 1;
        Integer n = IdentifierService.reserve('HT|' + sit.Term__c, 1)[0];
        String ticket = 'HT' + String.valueOf(n).leftPad(5, '0');
        Exam_Registration__c booking = new Exam_Registration__c(Registration__c = courseRegId, Sitting__c = sittingId, Status__c = 'Registered',
            Registered_At__c = now, Revision_Number__c = revision, Booking_Key__c = key,
            Ticket_Number__c = ticket, Ticket_Issued__c = now, Ticket_Status__c = 'Issued');
        insert booking;
        String feeNote = '';
        if (sit.Exam_Type__c == 'Supplementary') {          // a backlog exam is billed the moment it is booked
            Student_Charge__c fee = FinanceService.createSupplementaryCharge(booking.Id, reg.Semester_Enrollment__r.Program_Enrollment__r.Student__c,
                reg.Semester_Enrollment__r.Program_Enrollment__r.Intake__r.Curriculum__c, sit.Starts_At__c.date().addDays(-2));
            if (fee != null) { feeNote = ' A supplementary exam fee of ' + fee.Gross_Amount__c + ' was added to your charges.'; }
        }
        Contact st = reg.Semester_Enrollment__r.Program_Enrollment__r.Student__r;
        if (st.Email != null) {
            NotificationService.queueOne(new NotificationService.Request('Exam', reg.Semester_Enrollment__r.Program_Enrollment__r.Student__c, st.Email,
                'Hall ticket ' + ticket + ' for ' + sit.Course__r.Name,
                'Hello ' + st.FirstName + ',\n\nYour seat is booked for ' + sit.Course__r.Name + ' on ' + sit.Starts_At__c.format()
                + '. Hall ticket number: ' + ticket + '. Please carry it to the exam.', 'EXAM|' + key + '|' + revision));
        }
        return 'Booked. Hall ticket ' + ticket + ' for ' + sit.Course__r.Name + '.' + feeNote;
    }

    public static String withdraw(Id examRegId, String reason) {
        List<Exam_Registration__c> rows = [SELECT Id, Status__c, Sitting__c FROM Exam_Registration__c WHERE Id = :examRegId FOR UPDATE];
        if (rows.isEmpty()) { throw new ExamException('Exam booking not found.'); }
        Exam_Registration__c er = rows[0];
        if (er.Status__c == 'Withdrawn') { return 'Already withdrawn.'; }
        if (er.Status__c != 'Registered') { throw new ExamException('Only a booked exam can be withdrawn (status: ' + er.Status__c + ').'); }
        Exam_Sitting__c sit = [SELECT Starts_At__c, Withdrawal_Close__c FROM Exam_Sitting__c WHERE Id = :er.Sitting__c];
        Datetime now = System.now();
        if (sit.Withdrawal_Close__c != null && now > sit.Withdrawal_Close__c) {
            throw new ExamException('The withdrawal deadline was ' + sit.Withdrawal_Close__c.format() + '.');
        }
        if (now >= sit.Starts_At__c) { throw new ExamException('The exam has already started.'); }
        er.Status__c = 'Withdrawn';
        er.Withdrawn_At__c = now;
        er.Withdrawal_Reason__c = reason;
        er.Ticket_Status__c = 'Revoked';
        er.Booking_Key__c = null;          // frees the key so the student can book again later
        update er;
        String feeNote = '';
        List<Student_Charge__c> fees = [SELECT Id, Status__c FROM Student_Charge__c WHERE Exam_Registration__c = :er.Id AND Category__c = 'Supplementary Exam' AND Status__c != 'Voided'];
        List<Student_Charge__c> cancel = new List<Student_Charge__c>();
        for (Student_Charge__c c : fees) {
            if (c.Status__c == 'Open') { cancel.add(new Student_Charge__c(Id = c.Id, Status__c = 'Voided')); }
            else { feeNote = ' The exam fee was already paid (fully or partly), so finance must refund it.'; }
        }
        update cancel;
        if (!cancel.isEmpty()) { feeNote = ' The unpaid exam fee was cancelled.'; }
        return 'Withdrawn. The seat is released and the hall ticket is cancelled.' + feeNote;
    }
}