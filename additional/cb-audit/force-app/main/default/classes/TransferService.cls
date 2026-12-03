/**
 * TransferService - a student asks to move to another intake; an approver decides.
 * 1. submit(): checks the student is Active, the target is a different intake with a free seat, CGPA is at least 6.0 and no semester is Blocked, then files a Pending request.
 * 2. Only one Pending request per enrolment can exist, so double clicks create nothing new.
 * 3. approve(): re-checks everything under a lock, closes the old enrolment as Transferred, opens a new Active one in the target intake (linked back to the old one) and drops the open course registrations.
 * 4. reject(): needs a reason; the student is emailed either way.
 * 5. approve and reject are repeat-safe: a finished request is never processed twice.
 */
public with sharing class TransferService {

    public class TransferException extends Exception {}
    @TestVisible static final Decimal MIN_CGPA = 6.0;

    public static String submit(Id enrollmentId, Id targetIntakeId, String reason) {
        List<Program_Enrollment__c> locked = [SELECT Id FROM Program_Enrollment__c WHERE Id = :enrollmentId FOR UPDATE];
        if (locked.isEmpty()) { throw new TransferException('Enrolment not found.'); }
        Program_Enrollment__c pe = load(enrollmentId);
        if (String.isBlank(reason)) { throw new TransferException('Please give a reason for the transfer.'); }
        if (targetIntakeId == null) { throw new TransferException('Please choose the intake you want to move to.'); }
        if ([SELECT COUNT() FROM Program_Change_Request__c WHERE Enrollment__c = :enrollmentId AND Status__c = 'Pending'] > 0) {
            return 'A transfer request for this enrolment is already pending.';
        }
        String problem = problem(pe, targetIntakeId);
        if (problem != null) { throw new TransferException(problem); }
        Program_Change_Request__c req = new Program_Change_Request__c(Enrollment__c = enrollmentId, Target_Intake__c = targetIntakeId,
            Reason__c = reason, Status__c = 'Pending', Requested_At__c = System.now(), Eligibility_Verified__c = true);
        insert req;
        tell(pe.Student__c, req.Id, 'SUB', 'Your transfer request has been received', 'Your request to change intake is with the approver. You will be emailed the decision.');
        return 'Transfer request submitted. You will be emailed the decision.';
    }

    public static String approve(Id requestId, String notes) {
        List<Program_Change_Request__c> rows = [SELECT Id, Status__c, Enrollment__c, Target_Intake__c FROM Program_Change_Request__c WHERE Id = :requestId FOR UPDATE];
        if (rows.isEmpty()) { throw new TransferException('Request not found.'); }
        Program_Change_Request__c req = rows[0];
        if (req.Status__c == 'Completed') { return 'This transfer has already been completed.'; }
        if (req.Status__c != 'Pending') { throw new TransferException('Only Pending requests can be approved (this one is ' + req.Status__c + ').'); }
        List<Program_Enrollment__c> locked = [SELECT Id FROM Program_Enrollment__c WHERE Id = :req.Enrollment__c FOR UPDATE];
        List<Program_Intake__c> lockedIntake = [SELECT Id FROM Program_Intake__c WHERE Id = :req.Target_Intake__c FOR UPDATE];   // two approvals cannot take the last seat
        Program_Enrollment__c pe = load(req.Enrollment__c);
        String problem = problem(pe, req.Target_Intake__c);
        if (problem != null) { throw new TransferException('Cannot approve: ' + problem); }

        Date today = Date.today();
        update new Program_Enrollment__c(Id = pe.Id, Status__c = 'Transferred', Ends_On__c = today);
        insert new Program_Enrollment__c(Student__c = pe.Student__c, Intake__c = req.Target_Intake__c, Status__c = 'Active',
            Enrollment_type__c = 'Primary', Starts_On__c = today, Ends_On__c = pe.Ends_On__c > today ? pe.Ends_On__c : today.addYears(4),
            Origin_Key__c = 'TRANSFER|' + req.Id, Program_Enrollment__c = pe.Id);

        List<Course_Registration__c> open = [SELECT Id FROM Course_Registration__c
                                             WHERE Semester_Enrollment__r.Program_Enrollment__c = :pe.Id AND Status__c = 'Confirmed'];
        for (Course_Registration__c c : open) { c.Status__c = 'Dropped'; c.Open_Key__c = null; }
        update open;

        update new Program_Change_Request__c(Id = req.Id, Status__c = 'Completed', Decision_Notes__c = notes, Decided_At__c = System.now());
        tell(pe.Student__c, req.Id, 'OK', 'Your transfer was approved',
            'Your transfer has been approved and you are now enrolled in the new intake. ' + open.size() + ' open course registration(s) from the old intake were dropped.');
        return 'Transfer approved: the student now has a new active enrolment. ' + open.size() + ' open course registration(s) dropped.';
    }

    public static String reject(Id requestId, String notes) {
        if (String.isBlank(notes)) { throw new TransferException('Please give a reason for rejecting.'); }
        List<Program_Change_Request__c> rows = [SELECT Id, Status__c, Enrollment__c FROM Program_Change_Request__c WHERE Id = :requestId FOR UPDATE];
        if (rows.isEmpty()) { throw new TransferException('Request not found.'); }
        Program_Change_Request__c req = rows[0];
        if (req.Status__c == 'Rejected') { return 'This request was already rejected.'; }
        if (req.Status__c != 'Pending') { throw new TransferException('Only Pending requests can be rejected (this one is ' + req.Status__c + ').'); }
        update new Program_Change_Request__c(Id = req.Id, Status__c = 'Rejected', Decision_Notes__c = notes, Decided_At__c = System.now());
        Program_Enrollment__c pe = load(req.Enrollment__c);
        tell(pe.Student__c, req.Id, 'NO', 'Your transfer request was not approved', 'Your transfer request was not approved. Reason: ' + notes);
        return 'Transfer request rejected.';
    }

    /** Returns the first reason a move is not allowed, or null when it is fine. */
    private static String problem(Program_Enrollment__c pe, Id targetIntakeId) {
        if (pe.Status__c != 'Active') { return 'Only an Active enrolment can be transferred (this one is ' + pe.Status__c + ').'; }
        if (pe.Enrollment_type__c != 'Primary') { return 'Only a Primary enrolment can be transferred.'; }
        if (pe.Intake__c == targetIntakeId) { return 'The student is already in that intake.'; }
        List<Program_Intake__c> targets = [SELECT Id, Intake_Code__c, Capacity__c FROM Program_Intake__c WHERE Id = :targetIntakeId];
        if (targets.isEmpty()) { return 'Target intake not found.'; }
        if (pe.CGPA__c != null && pe.CGPA__c < MIN_CGPA) { return 'CGPA ' + pe.CGPA__c + ' is below the minimum of ' + MIN_CGPA + ' for a transfer.'; }
        if ([SELECT COUNT() FROM Semester_Enrollment__c WHERE Program_Enrollment__c = :pe.Id AND Status__c = 'Blocked'] > 0) {
            return 'A semester is Blocked because of backlogs, so a transfer is not allowed.';
        }
        Integer taken = [SELECT COUNT() FROM Program_Enrollment__c WHERE Intake__c = :targetIntakeId AND Status__c = 'Active'];
        if (taken >= targets[0].Capacity__c) { return targets[0].Intake_Code__c + ' has no free seat.'; }
        return null;
    }

    private static Program_Enrollment__c load(Id id) {
        return [SELECT Id, Student__c, Intake__c, Status__c, Enrollment_type__c, CGPA__c, Ends_On__c FROM Program_Enrollment__c WHERE Id = :id];
    }

    private static void tell(Id studentId, Id requestId, String code, String subject, String body) {
        Contact c = [SELECT Id, FirstName, Email FROM Contact WHERE Id = :studentId];
        if (c.Email == null) { return; }
        NotificationService.queueOne(new NotificationService.Request('Transfer', c.Id, c.Email, subject,
            'Hello ' + c.FirstName + ',\n\n' + body, 'TRF|' + requestId + '|' + code));
    }
}