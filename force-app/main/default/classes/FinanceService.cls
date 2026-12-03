/**
 * FinanceService - fees and payments.
 * 1. Charges come from the published Fee Schedule for the student's curriculum and semester (the newest one valid today).
 * 2. createOfferCharge(): the first tuition charge when an offer is accepted; createSemesterCharge(): tuition when a semester starts.
 *    Each charge has a unique key, so asking twice never creates two bills. No schedule = no charge (nothing breaks).
 * 3. recordPayment(): books a Posted payment and its allocation, then sets the charge to Part Paid or Paid. Overpayment and voided charges are refused.
 *    The same receipt reference cannot be booked twice, so a double click is harmless.
 * 4. When an admission charge is paid in full, enrollment is completed automatically (PRN, Program Enrollment, welcome email).
 *    If the deadline already passed the payment is still saved and the message says enrollment needs a person to look at it.
 * 5. What is still owed is always: gross - discount - posted allocations. Nothing is stored twice.
 */
public without sharing class FinanceService {

    public class FinanceException extends Exception {}

    // ---------------------------------------------------------------- charges
    private static Fee_Schedule__c findSchedule(String category, Id curriculumId, Decimal semesterNo) {
        Date today = Date.today();
        List<Fee_Schedule__c> found = [
            SELECT Id, Amount__c FROM Fee_Schedule__c
            WHERE Category__c = :category AND Curriculum__c = :curriculumId AND Semester_No__c = :semesterNo
              AND Status__c = 'Published' AND Valid_From__c <= :today AND (Valid_To__c = null OR Valid_To__c >= :today)
            ORDER BY Valid_From__c DESC LIMIT 1];
        return found.isEmpty() ? null : found[0];
    }

    /** Returns the charge Id, or null when no fee schedule applies. */
    public static Id createOfferCharge(Admission_Offer__c offer) {
        String key = 'OFFER|' + offer.Id;
        List<Student_Charge__c> have = [SELECT Id FROM Student_Charge__c WHERE Charge_Key__c = :key];
        if (!have.isEmpty()) { return have[0].Id; }
        List<Application__c> appRows = [SELECT Applicant__c, Pool__r.Program_Intake__r.Curriculum__c FROM Application__c WHERE Id = :offer.Application__c LIMIT 1];
        if (appRows.isEmpty()) { return null; }
        Application__c a = appRows[0];
        Fee_Schedule__c s = findSchedule('Tuition', a.Pool__r.Program_Intake__r.Curriculum__c, 1);
        if (s == null) { return null; }
        Date due = offer.Enroll_By__c != null ? offer.Enroll_By__c.date() : Date.today().addDays(5);
        Student_Charge__c c = new Student_Charge__c(Student__c = a.Applicant__c, Category__c = 'Tuition', Schedule__c = s.Id,
            Gross_Amount__c = s.Amount__c, Discount_Amount__c = 0, Due_Date__c = due, Status__c = 'Open', Charge_Key__c = key);
        insert c;
        return c.Id;
    }

    public static Id createSemesterCharge(Id semesterEnrollmentId, Id studentId, Id curriculumId, Integer semesterNo, Date due) {
        String key = 'SEM|' + semesterEnrollmentId;
        List<Student_Charge__c> have = [SELECT Id FROM Student_Charge__c WHERE Charge_Key__c = :key];
        if (!have.isEmpty()) { return have[0].Id; }
        Fee_Schedule__c s = findSchedule('Tuition', curriculumId, semesterNo);
        if (s == null) { return null; }
        Scholarship_Award__c award = ScholarshipService.pendingAward(semesterEnrollmentId, semesterNo);   // merit discount earned last semester
        Decimal discount = award == null ? 0 : (s.Amount__c * award.Rate_Percent__c / 100).setScale(2, RoundingMode.HALF_UP);
        Student_Charge__c c = new Student_Charge__c(Student__c = studentId, Category__c = 'Tuition', Schedule__c = s.Id,
            Semester_Enrollment__c = semesterEnrollmentId, Gross_Amount__c = s.Amount__c, Discount_Amount__c = discount,
            Due_Date__c = due == null ? Date.today().addDays(14) : due, Status__c = 'Open', Charge_Key__c = key);
        insert c;
        if (award != null) { update new Scholarship_Award__c(Id = award.Id, Status__c = 'Applied'); }
        return c.Id;
    }

    /** The fee for a supplementary (backlog) exam, created when the exam is booked. Returns null when no fee schedule applies. */
    public static Student_Charge__c createSupplementaryCharge(Id examRegistrationId, Id studentId, Id curriculumId, Date due) {
        String key = 'SUP|' + examRegistrationId;
        List<Student_Charge__c> have = [SELECT Id, Gross_Amount__c FROM Student_Charge__c WHERE Charge_Key__c = :key];
        if (!have.isEmpty()) { return have[0]; }
        Fee_Schedule__c s = findSchedule('Supplementary Exam', curriculumId, null);
        if (s == null) { return null; }
        Student_Charge__c c = new Student_Charge__c(Student__c = studentId, Category__c = 'Supplementary Exam', Schedule__c = s.Id, Exam_Registration__c = examRegistrationId,
            Gross_Amount__c = s.Amount__c, Discount_Amount__c = 0, Due_Date__c = due < Date.today() ? Date.today() : due, Status__c = 'Open', Charge_Key__c = key);
        insert c;
        return c;
    }

    // ---------------------------------------------------------------- balance
    /** What is still owed on one charge. */
    public static Decimal outstanding(Student_Charge__c ch) {
        Decimal net = (ch.Gross_Amount__c == null ? 0 : ch.Gross_Amount__c) - (ch.Discount_Amount__c == null ? 0 : ch.Discount_Amount__c);
        Decimal paid = 0;
        for (AggregateResult ar : [SELECT SUM(Amount__c) s FROM Payment_Allocation__c WHERE Charge__c = :ch.Id AND Status__c = 'Posted']) {
            if (ar.get('s') != null) { paid = (Decimal) ar.get('s'); }
        }
        return net - paid;
    }

    // ---------------------------------------------------------------- payment
    public static String recordPayment(Id chargeId, Decimal amount, String method, String receipt) {
        List<Student_Charge__c> locked = [SELECT Id FROM Student_Charge__c WHERE Id = :chargeId FOR UPDATE];
        if (locked.isEmpty()) { throw new FinanceException('Charge not found.'); }
        Student_Charge__c ch = [SELECT Id, Student__c, Status__c, Gross_Amount__c, Discount_Amount__c, Charge_Key__c FROM Student_Charge__c WHERE Id = :chargeId];
        if (ch.Status__c == 'Voided') { throw new FinanceException('This charge was cancelled and cannot be paid.'); }
        if (ch.Status__c == 'Paid') { return 'This charge is already paid in full.'; }
        if (!String.isBlank(receipt)) {
            Integer dup = [SELECT COUNT() FROM Payment__c WHERE Receipt_Reference__c = :receipt AND Student__c = :ch.Student__c AND Status__c = 'Posted'];
            if (dup > 0) { return 'A payment with receipt ' + receipt + ' was already recorded, so nothing was added.'; }
        }
        Decimal owed = outstanding(ch);
        if (amount == null) { amount = owed; }
        if (amount <= 0) { throw new FinanceException('The payment amount must be more than zero.'); }
        if (amount > owed) { throw new FinanceException('The amount ' + amount + ' is more than the ' + owed + ' still owed on this charge.'); }

        Payment__c p = new Payment__c(Student__c = ch.Student__c, Amount__c = amount, Method__c = String.isBlank(method) ? 'Other' : method,
            Receipt_Reference__c = receipt, Received_At__c = System.now(), Status__c = 'Posted');
        insert p;
        insert new Payment_Allocation__c(Payment__c = p.Id, Charge__c = ch.Id, Amount__c = amount, Status__c = 'Posted', Allocation_Key__c = p.Id + '|' + ch.Id);
        Boolean paidInFull = amount >= owed;
        update new Student_Charge__c(Id = ch.Id, Status__c = paidInFull ? 'Paid' : 'Part Paid');

        String msg = 'Payment of ' + amount + ' recorded' + (String.isBlank(receipt) ? '' : ' (receipt ' + receipt + ')') + '. '
            + (paidInFull ? 'The charge is paid in full.' : 'Still owed: ' + (owed - amount) + '.');
        if (paidInFull && ch.Charge_Key__c != null && ch.Charge_Key__c.startsWith('OFFER|')) {
            try {
                EnrollmentService.completeEnrollment((Id) ch.Charge_Key__c.substringAfter('OFFER|'));
                msg += ' Enrollment was completed automatically.';
            } catch (EnrollmentService.EnrollmentException e) {
                msg += ' The payment is saved, but enrollment could not be completed: ' + e.getMessage() + ' Please review this admission.';
            }
        }
        return msg;
    }
}