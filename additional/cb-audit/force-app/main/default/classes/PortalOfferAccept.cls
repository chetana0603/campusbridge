/**
 * PortalOfferAccept - lets a signed-in applicant accept or decline her own offer from the portal.
 * It works only on an offer whose application belongs to the given Contact.
 * Accept: marks the offer Accepted, sets the enrollment deadline, creates the first tuition charge (if a fee schedule is published)
 *         and queues the confirmation email (the scheduled sender delivers it).
 * Decline: marks the offer Declined, closes the application and queues an email. Admissions can press Allocate Seats to give the
 *         freed seat to the next person on the waitlist.
 * Staff keep using AdmissionService; this class is only used for portal users.
 */
public without sharing class PortalOfferAccept {

    public class PortalOfferException extends Exception {}

    private static Admission_Offer__c readMine(Id offerId, Id contactId) {
        List<Admission_Offer__c> rows = [
            SELECT Id, Status__c, Accept_By__c, Accepted_At__c, Enroll_By__c, Application__c
            FROM Admission_Offer__c
            WHERE Id = :offerId AND Application__r.Applicant__c = :contactId
            LIMIT 1];
        if (rows.isEmpty()) { throw new PortalOfferException('We could not find your offer. Please refresh the page and try again.'); }
        return rows[0];
    }

    private static void queueMail(String kind, Id sourceId, String recipient, String subject, String body, String eventKey) {
        if (String.isBlank(recipient)) { return; }
        List<Notification_Work__c> have = [SELECT Id FROM Notification_Work__c WHERE Event_Key__c = :eventKey LIMIT 1];
        if (!have.isEmpty()) { return; }
        insert new Notification_Work__c(
            Kind__c = kind, Source_Id__c = sourceId, Recipient__c = recipient, Status__c = 'Pending', Attempts__c = 0, Event_Key__c = eventKey,
            Payload__c = JSON.serialize(new Map<String, String>{'subject' => subject, 'body' => body}));
    }

    public static void accept(Id offerId, Id contactId) {
        Admission_Offer__c o = readMine(offerId, contactId);
        if (o.Status__c == 'Accepted') { return; }
        if (o.Status__c != 'Issued') { throw new PortalOfferException('This offer is ' + o.Status__c + ' and cannot be accepted.'); }
        if (o.Accept_By__c < System.now()) { throw new PortalOfferException('The acceptance deadline has passed. Please contact Admissions.'); }

        Campus_Policy__mdt pol = Campus_Policy__mdt.getInstance('UG_Default_2026');
        o.Status__c = 'Accepted';
        o.Accepted_At__c = System.now();
        o.Enroll_By__c = System.now().addDays(Integer.valueOf(pol.Enrollment_Days__c));
        update o;

        List<Application__c> apps = [SELECT Id, Applicant__c, Applicant__r.Email, Applicant__r.FirstName, Pool__r.Program_Intake__r.Curriculum__c
                                     FROM Application__c WHERE Id = :o.Application__c LIMIT 1];
        if (apps.isEmpty()) { return; }
        Application__c a = apps[0];

        // first tuition charge (skipped when no fee schedule is published)
        String key = 'OFFER|' + o.Id;
        List<Student_Charge__c> have = [SELECT Id FROM Student_Charge__c WHERE Charge_Key__c = :key LIMIT 1];
        if (have.isEmpty()) {
            Date today = Date.today();
            List<Fee_Schedule__c> sched = [
                SELECT Id, Amount__c FROM Fee_Schedule__c
                WHERE Category__c = 'Tuition' AND Curriculum__c = :a.Pool__r.Program_Intake__r.Curriculum__c AND Semester_No__c = 1
                  AND Status__c = 'Published' AND Valid_From__c <= :today AND (Valid_To__c = null OR Valid_To__c >= :today)
                ORDER BY Valid_From__c DESC LIMIT 1];
            if (!sched.isEmpty()) {
                insert new Student_Charge__c(Student__c = a.Applicant__c, Category__c = 'Tuition', Schedule__c = sched[0].Id,
                    Gross_Amount__c = sched[0].Amount__c, Discount_Amount__c = 0, Due_Date__c = o.Enroll_By__c.date(), Status__c = 'Open', Charge_Key__c = key);
            }
        }

        String first = a.Applicant__r.FirstName == null ? 'Applicant' : a.Applicant__r.FirstName;
        queueMail('Offer', o.Application__c, a.Applicant__r.Email, 'Offer accepted - complete your enrollment',
            'Dear ' + first + ',\n\nThank you for accepting. Please complete enrollment and fee payment by '
            + o.Enroll_By__c.format('dd MMM yyyy') + '.\n\nCampusBridge Admissions', 'ACCEPT|' + o.Id);
    }

    public static void decline(Id offerId, Id contactId) {
        Admission_Offer__c o = readMine(offerId, contactId);
        if (o.Status__c == 'Declined') { return; }
        if (o.Status__c != 'Issued' && o.Status__c != 'Accepted') { throw new PortalOfferException('This offer is ' + o.Status__c + ' and cannot be declined.'); }
        o.Status__c = 'Declined';
        o.Active_Application_Key__c = null;
        update o;

        List<Application__c> apps = [SELECT Id, Applicant__r.Email, Applicant__r.FirstName FROM Application__c WHERE Id = :o.Application__c LIMIT 1];
        if (apps.isEmpty()) { return; }
        Application__c a = apps[0];
        a.Status__c = 'Closed';
        a.Reason__c = 'Offer declined by applicant';
        update a;
        String first = a.Applicant__r.FirstName == null ? 'Applicant' : a.Applicant__r.FirstName;
        queueMail('Offer', a.Id, a.Applicant__r.Email, 'Your CampusBridge offer is closed',
            'Dear ' + first + ',\n\nYour admission offer is now declined.\n\nCampusBridge Admissions', 'DECLINED|' + a.Id);
    }
}