/**
 * PortalOfferAction - finds the signed-in applicant's current admission offer so the portal can show Accept / Decline.
 * 1. It looks only at offers on applications that belong to the signed-in person's own Contact.
 * 2. An offer that is Issued and still inside its deadline is returned with its id, ready for the accept / decline action.
 * 3. Otherwise it returns a plain sentence saying what happened to the latest offer (accepted, declined, expired) or that there is none.
 * It runs without sharing so a portal user needs no extra sharing rules; the filter on their own Contact is the safeguard.
 */
public without sharing class PortalOfferAction {

    public class Req { @InvocableVariable(label='Unused') public String note; }
    public class Res {
        @InvocableVariable(label='Offer Id') public Id offerId;
        @InvocableVariable(label='Has Open Offer') public Boolean found;
        @InvocableVariable(label='Message') public String message;
    }

    @InvocableMethod(label='CB Portal Offer' description='Finds the signed-in applicant\'s open offer, or explains why there is none')
    public static List<Res> lookup(List<Req> reqs) {
        Res one = describe(myContactId());
        List<Res> out = new List<Res>();
        Integer n = (reqs == null || reqs.isEmpty()) ? 1 : reqs.size();
        for (Integer i = 0; i < n; i++) { out.add(one); }
        return out;
    }

    private static Id myContactId() {
        List<User> u = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        return u.isEmpty() ? null : u[0].ContactId;
    }

    private static String fmt(Datetime d) { return d == null ? 'the deadline' : d.format('d MMM yyyy, h:mm a'); }

    public static Res describe(Id contactId) {
        Res r = new Res();
        r.found = false;
        if (contactId == null) { r.message = '<p>You do not have an offer yet.</p>'; return r; }

        List<Admission_Offer__c> offers = [
            SELECT Id, Status__c, Accept_By__c, Issued_At__c, Application__r.Pool__r.Name, Application__r.Pool__r.Program_Intake__r.Name
            FROM Admission_Offer__c
            WHERE Application__r.Applicant__c = :contactId
            ORDER BY Issued_At__c DESC NULLS LAST
            LIMIT 5
        ];
        if (offers.isEmpty()) { r.message = '<p>You do not have an offer yet. When Admissions selects you, it will appear here.</p>'; return r; }

        Admission_Offer__c latest = offers[0];
        String program = latest.Application__r != null && latest.Application__r.Pool__r != null && latest.Application__r.Pool__r.Program_Intake__r != null
            ? latest.Application__r.Pool__r.Program_Intake__r.Name : 'your programme';

        if (latest.Status__c == 'Issued' && latest.Accept_By__c != null && latest.Accept_By__c >= System.now()) {
            r.found = true;
            r.offerId = latest.Id;
            r.message = '<p><b>' + program.escapeHtml4() + '</b></p><p>Congratulations, you have been offered a seat. Please accept or decline before <b>'
                + fmt(latest.Accept_By__c) + '</b>. If you do not answer in time the seat is released.</p>';
        } else if (latest.Status__c == 'Issued') {
            r.message = '<p>Your offer for ' + program.escapeHtml4() + ' passed its deadline and can no longer be accepted. Please contact Admissions.</p>';
        } else if (latest.Status__c == 'Accepted') {
            r.message = '<p>You have accepted your offer for ' + program.escapeHtml4() + '. Pay your fee on the Pay page, then Admissions will complete your enrollment.</p>';
        } else if (latest.Status__c == 'Declined') {
            r.message = '<p>You declined your offer for ' + program.escapeHtml4() + '. The seat has been released.</p>';
        } else if (latest.Status__c == 'Expired') {
            r.message = '<p>Your offer for ' + program.escapeHtml4() + ' expired because it was not accepted in time.</p>';
        } else {
            r.message = '<p>Your offer for ' + program.escapeHtml4() + ' is: ' + String.valueOf(latest.Status__c).escapeHtml4() + '.</p>';
        }
        return r;
    }

    /** Reads one offer by Id (used by the accept / decline logic). Runs without sharing, like the lookup above. */
    public static Admission_Offer__c readOffer(Id offerId) {
        List<Admission_Offer__c> r = [SELECT Id, Status__c, Accept_By__c, Accepted_At__c, Enroll_By__c, Application__c FROM Admission_Offer__c WHERE Id = :offerId LIMIT 1];
        return r.isEmpty() ? null : r[0];
    }
}