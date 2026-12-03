/**
 * AdmissionService - seat allocation and the offer lifecycle.
 *  allocate(pool)  rank eligible applicants by merit, offer the free seats, waitlist the rest
 *  accept(offer)   applicant accepts inside the deadline
 *  decline(offer)  applicant declines; the seat goes to the next person on the waitlist
 *  expireDue()     offers nobody answered in time are expired; their seats are re-offered
 * The pool row is locked while we work, so two allocations can never hand out the same seat.
 * Every method is safe to run twice: it only acts on what is still pending.
 */
public without sharing class AdmissionService {

    public class AdmissionException extends Exception {}

    private class Ranked implements Comparable {
        Application__c app; Boolean higherFirst;
        Ranked(Application__c app, Boolean higherFirst) { this.app = app; this.higherFirst = higherFirst; }
        public Integer compareTo(Object other) {
            Ranked o = (Ranked) other;
            Decimal a = app.Merit_Value__c, b = o.app.Merit_Value__c;
            if (a != b) {
                Integer c = a > b ? 1 : -1;
                return higherFirst ? -c : c;           // best merit first
            }
            return app.Submitted_At__c <= o.app.Submitted_At__c ? -1 : 1;   // tie: earlier submission wins
        }
    }

    private static Campus_Policy__mdt policy() {
        return Campus_Policy__mdt.getInstance('UG_Default_2026');
    }

    // ---------------------------------------------------------------- allocate
    /** Returns a one-line summary, e.g. "Offered 2, waitlisted 1". */
    public static String allocate(Id poolId) {
        Admission_Pool__c pool = [SELECT Id, Capacity__c, Ranking_Direction__c, Minimum_Eligible__c, Maximum_Eligible__c
                                  FROM Admission_Pool__c WHERE Id = :poolId FOR UPDATE];
        Integer used = [SELECT COUNT() FROM Application__c WHERE Pool__c = :poolId AND Status__c IN ('Offered', 'Enrolled')];
        Integer free = Math.max(0, Integer.valueOf(pool.Capacity__c) - used);
        Boolean higherFirst = pool.Ranking_Direction__c != 'Lower First';
        String screening = ScreeningService.screen(pool);        // new applications are checked automatically before anyone is ranked

        List<Ranked> ranked = new List<Ranked>();
        List<Application__c> rankRows = [SELECT Id, Name, Status__c, Merit_Value__c, Submitted_At__c, Applicant__c, Applicant__r.Email, Applicant__r.FirstName
                                 FROM Application__c
                                 WHERE Pool__c = :poolId AND Status__c IN ('Eligible', 'Waitlisted')
                                   AND Evidence_Verified__c = true AND Merit_Value__c != null AND Submitted_At__c != null];
        for (Application__c a : rankRows) {
            if (pool.Minimum_Eligible__c != null && a.Merit_Value__c < pool.Minimum_Eligible__c) { continue; }
            if (pool.Maximum_Eligible__c != null && a.Merit_Value__c > pool.Maximum_Eligible__c) { continue; }
            ranked.add(new Ranked(a, higherFirst));
        }
        ranked.sort();

        Datetime now = System.now();
        Decimal hours = policy().Acceptance_Hours__c;
        List<Admission_Offer__c> offers = new List<Admission_Offer__c>();
        List<Application__c> changed = new List<Application__c>();
        List<NotificationService.Request> mails = new List<NotificationService.Request>();
        Integer offered = 0, waitlisted = 0;

        for (Integer i = 0; i < ranked.size(); i++) {
            Application__c a = ranked[i].app;
            String first = a.Applicant__r.FirstName;
            if (i < free) {
                offers.add(new Admission_Offer__c(Application__c = a.Id, Status__c = 'Issued', Issued_At__c = now,
                    Accept_By__c = now.addHours(Integer.valueOf(hours)), Active_Application_Key__c = a.Id));
                changed.add(new Application__c(Id = a.Id, Status__c = 'Offered'));
                mails.add(new NotificationService.Request('Offer', a.Id, a.Applicant__r.Email,
                    'Your CampusBridge admission offer',
                    'Dear ' + first + ',\n\nCongratulations - you have been offered a seat. Please accept within ' + hours
                    + ' hours (by ' + now.addHours(Integer.valueOf(hours)).format('dd MMM yyyy HH:mm') + ') or the seat will be released.\n\nCampusBridge Admissions',
                    'OFFER|' + a.Id));
                offered++;
            } else if (a.Status__c != 'Waitlisted') {
                changed.add(new Application__c(Id = a.Id, Status__c = 'Waitlisted'));
                mails.add(new NotificationService.Request('Application', a.Id, a.Applicant__r.Email,
                    'You are on the CampusBridge waitlist',
                    'Dear ' + first + ',\n\nAll seats are currently taken. You are on the waitlist and we will email you if a seat is released.\n\nCampusBridge Admissions',
                    'WAIT|' + a.Id));
                waitlisted++;
            }
        }
        if (!offers.isEmpty()) { insert offers; }
        if (!changed.isEmpty()) { update changed; }
        NotificationService.queue(mails);
        return 'Offered ' + offered + ', newly waitlisted ' + waitlisted + ' (seats free before run: ' + free + ')' + screening;
    }

    // ------------------------------------------------------------------ accept
    public static void accept(Id offerId) {
        Admission_Offer__c o = lockOffer(offerId);
        if (o.Status__c == 'Accepted') { return; }                       // already done - nothing to do
        if (o.Status__c != 'Issued') { throw new AdmissionException('This offer is ' + o.Status__c + ' and cannot be accepted.'); }
        if (o.Accept_By__c < System.now()) {
            closeOffers(new List<Admission_Offer__c>{o}, 'Expired', 'Offer not accepted in time');
            throw new AdmissionException('The acceptance deadline has passed; the offer expired.');
        }
        o.Status__c = 'Accepted';
        o.Accepted_At__c = System.now();
        o.Enroll_By__c = System.now().addDays(Integer.valueOf(policy().Enrollment_Days__c));
        update o;
        FinanceService.createOfferCharge(o);                              // the first tuition bill (skipped if no fee schedule is published)
        List<Application__c> appRows = [SELECT Applicant__r.Email, Applicant__r.FirstName FROM Application__c WHERE Id = :o.Application__c LIMIT 1];
        if (appRows.isEmpty()) { throw new AdmissionException('The application for this offer could not be read.'); }
        Application__c a = appRows[0];
        NotificationService.queueOne(new NotificationService.Request('Offer', o.Application__c, a.Applicant__r.Email,
            'Offer accepted - complete your enrollment',
            'Dear ' + a.Applicant__r.FirstName + ',\n\nThank you for accepting. Please complete enrollment and fee payment by '
            + o.Enroll_By__c.format('dd MMM yyyy') + '.\n\nCampusBridge Admissions', 'ACCEPT|' + o.Id));
    }

    // ----------------------------------------------------------------- decline
    public static void decline(Id offerId) {
        Admission_Offer__c o = lockOffer(offerId);
        if (o.Status__c == 'Declined') { return; }
        if (o.Status__c != 'Issued' && o.Status__c != 'Accepted') {
            throw new AdmissionException('This offer is ' + o.Status__c + ' and cannot be declined.');
        }
        closeOffers(new List<Admission_Offer__c>{o}, 'Declined', 'Offer declined by applicant');
    }

    // --------------------------------------------------------------- expiry run
    /** Used by the scheduled batch. Expires the given offers if they are still overdue. */
    public static Integer expire(Set<Id> offerIds) {
        Datetime now = System.now();
        List<Admission_Offer__c> due = [SELECT Id, Status__c, Application__c FROM Admission_Offer__c
                                        WHERE Id IN :offerIds
                                          AND ((Status__c = 'Issued' AND Accept_By__c < :now)
                                            OR (Status__c = 'Accepted' AND Enroll_By__c < :now)) FOR UPDATE];
        if (!due.isEmpty()) { closeOffers(due, 'Expired', 'Offer not completed in time'); }
        return due.size();
    }

    /** Expires everything overdue right now (for manual runs). */
    public static Integer expireDue() {
        Datetime now = System.now();
        Map<Id, Admission_Offer__c> due = new Map<Id, Admission_Offer__c>([SELECT Id FROM Admission_Offer__c
            WHERE (Status__c = 'Issued' AND Accept_By__c < :now) OR (Status__c = 'Accepted' AND Enroll_By__c < :now)]);
        return due.isEmpty() ? 0 : expire(due.keySet());
    }

    // ----------------------------------------------------------------- helpers
    private static Admission_Offer__c lockOffer(Id offerId) {
        Admission_Offer__c viaPortal = PortalOfferAction.readOffer(offerId);
        if (viaPortal == null) { throw new AdmissionException('This offer could not be read even by the portal reader (id ' + offerId + ').'); }
        return viaPortal;
    }

    /** Ends offers (Declined/Expired), frees the key, closes the application, then re-offers freed seats. */
    private static void closeOffers(List<Admission_Offer__c> offers, String newStatus, String reason) {
        Set<Id> appIds = new Set<Id>();
        for (Admission_Offer__c o : offers) {
            o.Status__c = newStatus;
            o.Active_Application_Key__c = null;           // frees the unique key
            appIds.add(o.Application__c);
        }
        update offers;
        List<Application__c> apps = [SELECT Id, Pool__c, Applicant__r.Email, Applicant__r.FirstName FROM Application__c WHERE Id IN :appIds];
        Set<Id> pools = new Set<Id>();
        List<NotificationService.Request> mails = new List<NotificationService.Request>();
        for (Application__c a : apps) {
            a.Status__c = 'Closed';
            a.Reason__c = reason;
            pools.add(a.Pool__c);
            mails.add(new NotificationService.Request('Offer', a.Id, a.Applicant__r.Email, 'Your CampusBridge offer is closed',
                'Dear ' + a.Applicant__r.FirstName + ',\n\nYour admission offer is now ' + newStatus.toLowerCase() + '.\n\nCampusBridge Admissions',
                newStatus.toUpperCase() + '|' + a.Id));
        }
        update apps;
        NotificationService.queue(mails);
        for (Id poolId : pools) { allocate(poolId); }     // next person on the waitlist gets the seat
    }
}