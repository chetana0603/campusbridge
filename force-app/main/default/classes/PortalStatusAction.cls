/**
 * PortalStatusAction - tells a signed-in applicant, in plain words, where their application stands.
 * 1. It reads only the records that belong to the signed-in person's own Contact, so it never shows anyone else's data.
 * 2. It looks at each application, its latest offer, and any charges still open.
 * 3. The result is a short message with the next step, for the portal Status screen flow.
 * It runs without sharing so a portal user needs no extra sharing rules; the filter on their own Contact is the safeguard.
 */
public without sharing class PortalStatusAction {

    public class Req { @InvocableVariable(label='Unused') public String note; }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Portal Status' description='Plain-language status of the signed-in person\'s applications, offers and open charges')
    public static List<Res> status(List<Req> reqs) {
        List<Res> out = new List<Res>();
        String text;
        Boolean ok = true;
        try { text = describe(myContactId()); }
        catch (Exception e) { text = '<p>We could not load your status right now. Please try again in a moment.</p>'; ok = false; }
        Integer n = (reqs == null || reqs.isEmpty()) ? 1 : reqs.size();
        for (Integer i = 0; i < n; i++) { Res r = new Res(); r.message = text; r.success = ok; out.add(r); }
        return out;
    }

    private static Id myContactId() {
        List<User> u = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        return u.isEmpty() ? null : u[0].ContactId;
    }

    private static String fmt(Datetime d) { return d == null ? 'the deadline' : d.format('d MMM yyyy, h:mm a'); }
    private static String safe(String s) { return s == null ? '' : s.escapeHtml4(); }

    public static String describe(Id contactId) {
        if (contactId == null) { return '<p>Nothing to show yet. Open the Apply page to start your application.</p>'; }

        List<Application__c> apps = [
            SELECT Id, Status__c, Submitted_At__c, Stage_Entered_At__c, Pool__r.Name, Pool__r.Program_Intake__r.Name
            FROM Application__c WHERE Applicant__c = :contactId ORDER BY Submitted_At__c DESC NULLS LAST
        ];
        if (apps.isEmpty()) { return '<p>You have not applied yet. Open the Apply page to start your application.</p>'; }

        Map<Id, Admission_Offer__c> offerByApp = new Map<Id, Admission_Offer__c>();
        for (Admission_Offer__c o : [
            SELECT Id, Application__c, Status__c, Issued_At__c, Accept_By__c, Enroll_By__c
            FROM Admission_Offer__c WHERE Application__c IN :apps ORDER BY Issued_At__c ASC NULLS FIRST
        ]) { offerByApp.put(o.Application__c, o); }   // latest offer wins

        Integer openCharges = 0; Decimal due = 0;
        for (Student_Charge__c c : [
            SELECT Gross_Amount__c, Discount_Amount__c FROM Student_Charge__c
            WHERE Student__c = :contactId AND Status__c NOT IN ('Paid', 'Voided')
        ]) {
            openCharges++;
            due += (c.Gross_Amount__c == null ? 0 : c.Gross_Amount__c) - (c.Discount_Amount__c == null ? 0 : c.Discount_Amount__c);
        }

        String html = '';
        for (Application__c a : apps) {
            String place = a.Pool__r != null && a.Pool__r.Program_Intake__r != null ? a.Pool__r.Program_Intake__r.Name : 'Your application';
            String route = a.Pool__r != null ? a.Pool__r.Name : null;
            html += '<p><b>' + safe(place) + (route == null ? '' : ' - ' + safe(route)) + '</b><br/>';
            html += 'Application status: <b>' + safe(a.Status__c) + '</b>';
            if (a.Stage_Entered_At__c != null) { html += ' (since ' + a.Stage_Entered_At__c.format('d MMM yyyy') + ')'; }
            html += '</p>';

            Admission_Offer__c o = offerByApp.get(a.Id);
            String next;
            if (o != null) {
                if (o.Status__c == 'Issued') { next = 'You have an offer. Accept or decline it before ' + fmt(o.Accept_By__c) + ' on the Offers page.'; }
                else if (o.Status__c == 'Accepted') {
                    next = 'You accepted the offer.';
                    if (openCharges > 0) { next += ' Pay your ' + openCharges + ' open charge' + (openCharges > 1 ? 's' : '') + ' (INR ' + due.setScale(2) + ') on the Pay page.'; }
                    next += ' Admissions will complete your enrollment before ' + fmt(o.Enroll_By__c) + '.';
                }
                else if (o.Status__c == 'Declined') { next = 'You declined this offer. The seat has been released.'; }
                else if (o.Status__c == 'Expired') { next = 'This offer expired because it was not accepted in time.'; }
                else { next = 'Offer status: ' + safe(o.Status__c) + '.'; }
            } else if (a.Status__c == 'Submitted') { next = 'We have received your application. Admissions will review it and you will see an offer here if you are selected.'; }
            else if (a.Status__c == 'Waitlisted') { next = 'You are on the waiting list. An offer will appear here if a seat opens.'; }
            else if (a.Status__c == 'Rejected') { next = 'Your application was not successful this time.'; }
            else if (a.Status__c == 'Closed') { next = 'This application is closed.'; }
            else { next = 'Admissions is working on your application.'; }
            html += '<p>' + next + '</p>';
        }
        return html;
    }
}