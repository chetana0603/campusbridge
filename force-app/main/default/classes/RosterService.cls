/**
 * RosterService - decides when an intake's roster can be closed and does it.
 * 1. An intake is ready when applications have closed, every offer has been answered or has expired (none Issued or Accepted),
 *    and at least one student is enrolled.
 * 2. When ready, it gives every enrolled student an SRN in alphabetical order and marks the intake Enrollment Closed.
 * 3. The hourly job checks every intake in "Offers In Progress", so nobody has to remember to click anything; the button does the same check on demand.
 * 4. Running it again never changes anything: an intake that is already finalized is reported, not touched.
 */
public with sharing class RosterService {

    public static String finalizeIfDone(Id intakeId) {
        List<Program_Intake__c> rows = [SELECT Id, Intake_Code__c, Roster_Finalized_At__c, Applications_Close__c FROM Program_Intake__c WHERE Id = :intakeId];
        if (rows.isEmpty()) { return 'Intake not found.'; }
        Program_Intake__c i = rows[0];
        if (i.Roster_Finalized_At__c != null) { return i.Intake_Code__c + ': roster was already finalized.'; }
        if (i.Applications_Close__c != null && i.Applications_Close__c > System.now()) { return i.Intake_Code__c + ': applications are still open.'; }
        Integer open = [SELECT COUNT() FROM Admission_Offer__c WHERE Status__c IN ('Issued', 'Accepted') AND Application__r.Pool__r.Program_Intake__c = :intakeId];
        if (open > 0) { return 'Not yet: ' + open + ' offer(s) are still waiting for an answer or for enrolment.'; }
        Integer enrolled = [SELECT COUNT() FROM Program_Enrollment__c WHERE Intake__c = :intakeId AND Status__c = 'Active'];
        if (enrolled == 0) { return 'Nothing to finalize yet: no student is enrolled in ' + i.Intake_Code__c + '.'; }
        Integer issued = EnrollmentService.finalizeRoster(intakeId);
        return 'Roster finalized: ' + issued + ' SRN(s) issued and ' + i.Intake_Code__c + ' is now Enrollment Closed.';
    }
}