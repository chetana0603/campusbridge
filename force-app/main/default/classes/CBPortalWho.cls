/**
 * CBPortalWho - one call that tells the portal page who is signed in and what they should see.
 * 1. A person with a Program Enrollment is a STUDENT; anyone else with a Contact is an APPLICANT.
 * 2. For applicants it returns their applications, the plain-words status, and the open offer (if any).
 * 3. Accept and decline reuse PortalOfferAccept, the same code the offer flow uses.
 * Every block is wrapped so one missing permission cannot blank the whole page.
 */
public without sharing class CBPortalWho {

    public class AppLine {
        @AuraEnabled public String intake;
        @AuraEnabled public String route;
        @AuraEnabled public String status;
        @AuraEnabled public String reason;
        @AuraEnabled public Decimal merit;
        @AuraEnabled public Datetime submittedAt;
    }
    public class ChargeLine {
        @AuraEnabled public String category;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public String status;
    }
    public class Who {
        @AuraEnabled public String name;
        @AuraEnabled public String firstName;
        @AuraEnabled public Boolean isStudent = false;
        @AuraEnabled public Boolean isApplicant = false;
        @AuraEnabled public Boolean signedIn = false;
        @AuraEnabled public String prn;
        @AuraEnabled public String srn;
        @AuraEnabled public String intake;
        @AuraEnabled public String statusText;
        @AuraEnabled public List<AppLine> applications = new List<AppLine>();
        @AuraEnabled public List<ChargeLine> charges = new List<ChargeLine>();
        @AuraEnabled public Decimal amountDue = 0;
        @AuraEnabled public Boolean offerFound = false;
        @AuraEnabled public String offerId;
        @AuraEnabled public String offerMessage;
        @AuraEnabled public String problem;
    }

    private static Id myContactId() {
        List<User> me = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        return me.isEmpty() ? null : me[0].ContactId;
    }

    @AuraEnabled(cacheable=false)
    public static Who whoAmI() {
        Who w = new Who();
        Id cid = myContactId();
        if (cid == null) { w.problem = 'This page shows your own CampusBridge record. Please sign in with your portal login.'; return w; }
        w.signedIn = true;

        try {
            Contact c = [SELECT Name, FirstName, Personal_registration_no__c FROM Contact WHERE Id = :cid LIMIT 1];
            w.name = c.Name; w.firstName = c.FirstName; w.prn = c.Personal_registration_no__c;
        } catch (Exception e) { /* name is cosmetic */ }

        try {
            List<Program_Enrollment__c> pes = [SELECT SRN__c, Intake__r.Intake_Code__c FROM Program_Enrollment__c
                WHERE Student__c = :cid AND Status__c != 'Withdrawn' ORDER BY CreatedDate DESC LIMIT 1];
            if (!pes.isEmpty()) {
                w.isStudent = true;
                w.srn = pes[0].SRN__c;
                w.intake = pes[0].Intake__r == null ? null : pes[0].Intake__r.Intake_Code__c;
            }
        } catch (Exception e) { w.problem = 'Could not read your enrolment: ' + e.getMessage(); }

        w.isApplicant = !w.isStudent;
        if (w.isStudent) { return w; }

        try {
            for (Application__c a : [SELECT Status__c, Reason__c, Merit_Value__c, Submitted_At__c, Pool__r.Route_Code__c,
                    Pool__r.Program_Intake__r.Intake_Code__c FROM Application__c
                    WHERE Applicant__c = :cid ORDER BY Submitted_At__c DESC NULLS LAST LIMIT 20]) {
                AppLine l = new AppLine();
                l.status = a.Status__c; l.reason = a.Reason__c; l.merit = a.Merit_Value__c; l.submittedAt = a.Submitted_At__c;
                if (a.Pool__r != null) {
                    l.route = a.Pool__r.Route_Code__c;
                    l.intake = a.Pool__r.Program_Intake__r == null ? null : a.Pool__r.Program_Intake__r.Intake_Code__c;
                }
                w.applications.add(l);
            }
        } catch (Exception e) { w.problem = 'Could not read your applications: ' + e.getMessage(); }

        try { w.statusText = plain(PortalStatusAction.describe(cid)); } catch (Exception e) { /* optional */ }

        try {
            PortalOfferAction.Res r = PortalOfferAction.describe(cid);
            w.offerFound = r.found == true;
            w.offerId = r.offerId;
            w.offerMessage = plain(r.message);
        } catch (Exception e) { /* optional */ }

        try {
            for (Student_Charge__c s : [SELECT Category__c, Gross_Amount__c, Discount_Amount__c, Due_Date__c, Status__c
                    FROM Student_Charge__c WHERE Student__c = :cid ORDER BY Due_Date__c DESC NULLS LAST LIMIT 20]) {
                ChargeLine f = new ChargeLine();
                f.category = s.Category__c;
                f.amount = (s.Gross_Amount__c == null ? 0 : s.Gross_Amount__c) - (s.Discount_Amount__c == null ? 0 : s.Discount_Amount__c);
                f.dueDate = s.Due_Date__c; f.status = s.Status__c;
                w.charges.add(f);
                if (s.Status__c == 'Open' || s.Status__c == 'Part Paid') { w.amountDue += f.amount; }
            }
        } catch (Exception e) { /* optional */ }

        return w;
    }

    /** The status helpers return little HTML documents; the portal card wants readable sentences. */
    private static String plain(String html) {
        if (String.isBlank(html)) { return html; }
        String t = html.replaceAll('(?i)<br\\s*/?>', ' ').replaceAll('(?i)</p>', ' ');
        t = t.stripHtmlTags();
        return t.replaceAll('[ \\t]+', ' ').trim();
    }

    @AuraEnabled
    public static String respond(String offerId, Boolean accept) {
        Id cid = myContactId();
        if (cid == null) { throw new AuraHandledException('Please sign in with your portal login.'); }
        try {
            if (accept == true) {
                PortalOfferAccept.accept((Id) offerId, cid);
                return 'Offer accepted. Please pay the tuition charge before the deadline in your email.';
            }
            PortalOfferAccept.decline((Id) offerId, cid);
            return 'Offer declined. The seat has been released.';
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}
