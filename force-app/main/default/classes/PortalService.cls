/**
 * PortalService - what a signed-in applicant or student can do on the portal.
 * 1. submitApplication: the person picks a program route (admission pool) and enters their score; we file one Application for them.
 * 2. claimPayment: the person says "I paid this much for this charge" - saved as a Draft payment, nothing is credited yet.
 * 3. verifyClaim: the finance desk checks the money arrived, then approves (recorded through FinanceService) or rejects.
 * 4. Everything is tied to the logged-in person's own Contact, so nobody can act for someone else.
 */
public without sharing class PortalService {

    public class PortalException extends Exception {}

    /** The Contact behind the logged-in portal user. Staff can pass a contact explicitly (for demos). */
    public static Id myContact(Id staffContactId) {
        Id cid = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId()].ContactId;
        if (cid != null) { return cid; }
        if (staffContactId != null) { return staffContactId; }
        throw new PortalException('This action is for portal users. Please sign in on the portal.');
    }

    // ---------------------------------------------------------------- apply
    /** Everything an applicant fills in besides the route and score. */
    public class Details {
        public Date birthdate; public String phone; public String gender; public String nationality;
        public String guardianName; public String guardianPhone;
        public String previousInstitution; public String board; public String qualifyingExam; public Integer passingYear;
        public String category; public String statement;
    }

    // Old three-argument call (kept for tests and demos): no extra details are required.
    public static String submitApplication(Id poolId, Decimal merit, Id staffContactId) {
        return submitApplication(poolId, merit, staffContactId, null);
    }

    public static String submitApplication(Id poolId, Decimal merit, Id staffContactId, Details d) {
        Id cid = myContact(staffContactId);
        if (d != null) {
            List<String> missing = new List<String>();
            if (d.birthdate == null) { missing.add('date of birth'); }
            if (String.isBlank(d.phone)) { missing.add('phone number'); }
            if (String.isBlank(d.guardianName)) { missing.add('guardian name'); }
            if (String.isBlank(d.guardianPhone)) { missing.add('guardian phone'); }
            if (String.isBlank(d.previousInstitution)) { missing.add('previous school or college'); }
            if (String.isBlank(d.board)) { missing.add('board or university'); }
            if (String.isBlank(d.qualifyingExam)) { missing.add('qualifying exam'); }
            if (d.passingYear == null) { missing.add('passing year'); }
            if (String.isBlank(d.category)) { missing.add('admission category'); }
            if (!missing.isEmpty()) { throw new PortalException('Please fill in: ' + String.join(missing, ', ') + '.'); }
            if (d.birthdate > Date.today().addYears(-14)) { throw new PortalException('Please check your date of birth.'); }
        }
        if (poolId == null) { throw new PortalException('Please choose a program route.'); }
        if (merit == null || merit < 0) { throw new PortalException('Please enter your score.'); }
        List<Admission_Pool__c> pools = [SELECT Id, Name, Program_Intake__c, Program_Intake__r.Status__c, Program_Intake__r.Applications_Open__c, Program_Intake__r.Applications_Close__c,
            Program_Intake__r.Intake_Code__c FROM Admission_Pool__c WHERE Id = :poolId];
        if (pools.isEmpty()) { throw new PortalException('That program route was not found.'); }
        Admission_Pool__c p = pools[0];
        if (p.Program_Intake__r.Status__c != 'Open') {
            throw new PortalException(
                'This intake is not accepting new applications.'
            );
        }
        Datetime now = System.now();
        if (p.Program_Intake__r.Applications_Open__c != null && p.Program_Intake__r.Applications_Open__c > now) { throw new PortalException('Applications for ' + p.Program_Intake__r.Intake_Code__c + ' have not opened yet.'); }
        if (p.Program_Intake__r.Applications_Close__c != null && p.Program_Intake__r.Applications_Close__c < now) { throw new PortalException('Applications for ' + p.Program_Intake__r.Intake_Code__c + ' are closed.'); }
        // one application per person per intake (the unique key also protects against a double click)
        String key = cid + '-' + p.Program_Intake__c;
        List<Application__c> mine = [SELECT Id, Status__c FROM Application__c WHERE Application_Key__c = :key];
        if (!mine.isEmpty()) { return 'You already applied for ' + p.Program_Intake__r.Intake_Code__c + ' (status: ' + mine[0].Status__c + ').'; }
        Application__c app = new Application__c(Pool__c = p.Id, Applicant__c = cid, Merit_Value__c = merit, Status__c = 'Submitted', Submitted_At__c = now,
            Stage_Entered_At__c = now, Application_Key__c = key);
        if (d != null) {
            app.Previous_Institution__c = d.previousInstitution; app.Board_or_University__c = d.board; app.Qualifying_Exam__c = d.qualifyingExam;
            app.Passing_Year__c = d.passingYear; app.Category__c = d.category; app.Statement__c = d.statement;
            // the person's own details live on the Contact so they carry over to the student record
            // Narrow elevation: the portal writes these protected fields on the person's own record.
            Database.update(new Contact(Id = cid, Birthdate = d.birthdate, Phone = d.phone, Gender__c = d.gender, Nationality__c = d.nationality,
                Guardian_Name__c = d.guardianName, Guardian_Phone__c = d.guardianPhone), AccessLevel.SYSTEM_MODE);
        }
        // Status, keys and timestamps are system-written, so the insert is elevated. The record is
        // still built here from validated input only: the browser cannot set any of those fields.
        Database.insert(app, AccessLevel.SYSTEM_MODE);
        return 'Application submitted for ' + p.Program_Intake__r.Intake_Code__c + '. The admissions desk will verify your documents next.';
    }

    // ---------------------------------------------------------------- pay
    public static String claimPayment(Id chargeId, Decimal amount, String method, String receipt, Id staffContactId) {
        Id cid = myContact(staffContactId);
        if (String.isBlank(receipt)) { throw new PortalException('Please enter your receipt or transaction reference.'); }
        List<Student_Charge__c> rows = [SELECT Id, Student__c, Status__c, Gross_Amount__c, Discount_Amount__c FROM Student_Charge__c WHERE Id = :chargeId];
        if (rows.isEmpty() || rows[0].Student__c != cid) { throw new PortalException('That charge is not yours.'); }
        Student_Charge__c ch = rows[0];
        if (ch.Status__c == 'Paid' || ch.Status__c == 'Voided') { throw new PortalException('This charge is already ' + ch.Status__c.toLowerCase() + '.'); }
        Decimal owed = FinanceService.outstanding(ch);
        if (amount == null) { amount = owed; }
        if (amount <= 0 || amount > owed) { throw new PortalException('The amount must be between 0 and the ' + owed + ' still owed.'); }
        Integer dup = [SELECT COUNT() FROM Payment__c WHERE Student__c = :cid AND Receipt_Reference__c = :receipt AND Status__c IN ('Draft', 'Posted')];
        if (dup > 0) { return 'You already sent a claim with reference ' + receipt + '. The finance desk will verify it.'; }
        try {
            insert new Payment__c(Student__c = cid, Amount__c = amount, Method__c = String.isBlank(method) ? 'Other' : method, Receipt_Reference__c = receipt,
                Received_At__c = System.now(), Status__c = 'Draft', Claimed_Charge__c = ch.Id);
        } catch (DmlException e) {
            // the receipt reference is unique across all payments
            throw new PortalException('The reference ' + receipt + ' is already used on another payment. Please check it and try again.');
        }
        return 'Thank you. Your claim of ' + amount + ' (reference ' + receipt + ') was sent. It is credited once the finance desk confirms the money arrived.';
    }

    // ---------------------------------------------------------------- finance verifies
    public static String verifyClaim(Id paymentId, Boolean approve) {
        List<Payment__c> rows = [SELECT Id, Student__c, Amount__c, Method__c, Receipt_Reference__c, Status__c, Claimed_Charge__c FROM Payment__c WHERE Id = :paymentId FOR UPDATE];
        if (rows.isEmpty()) { throw new PortalException('That claim was not found.'); }
        Payment__c c = rows[0];
        if (c.Status__c != 'Draft' || c.Claimed_Charge__c == null) { return 'This payment is not an open claim, so nothing was changed.'; }
        if (approve != true) {
            update new Payment__c(Id = c.Id, Status__c = 'Reversed');
            return 'Claim rejected. The student is not credited.';
        }
        // The receipt reference is unique, so the draft claim must go before the real payment is posted with the same reference.
        // If posting fails for any reason, the claim is put back exactly as it was.
        Savepoint sp = Database.setSavepoint();
        try {
            PortalDraftRemover.remove(c.Id);
            String msg = FinanceService.recordPayment(c.Claimed_Charge__c, c.Amount__c, c.Method__c, c.Receipt_Reference__c);
            return 'Claim approved. ' + msg;
        } catch (Exception e) {
            Database.rollback(sp);
            throw new PortalException('The claim could not be approved: ' + e.getMessage());
        }
    }
}