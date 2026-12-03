/**
 * ScreeningService - checks new applications automatically, so nobody sorts them by hand.
 * 1. It looks only at Submitted applications whose documents are verified; unverified ones are left alone until someone verifies them.
 * 2. Merit inside the pool's allowed range -> Eligible (and ranked at the next allocation).
 * 3. Merit outside the range -> Rejected, with the reason written on the application and an email to the applicant.
 * 4. Merit missing -> Needs Correction, with a reason, so the applicant can fix it.
 * 5. It runs at the start of every seat allocation (the hourly job and the button), and running it twice changes nothing: only Submitted applications are touched.
 */
public with sharing class ScreeningService {

    /** Screens one pool; returns a short note to append to the allocation message ('' when nothing changed). */
    public static String screen(Admission_Pool__c pool) {
        Integer eligible = 0, rejected = 0, correction = 0;
        Id poolRecordId = pool.Id;
        List<Application__c> changed = new List<Application__c>();
        List<NotificationService.Request> mails = new List<NotificationService.Request>();
        Datetime now = System.now();
        List<Application__c> toScreen = [SELECT Id, Merit_Value__c, Applicant__c, Applicant__r.Email, Applicant__r.FirstName
                                         FROM Application__c WHERE Pool__c = :poolRecordId AND Status__c = 'Submitted' AND Evidence_Verified__c = true];
        for (Application__c a : toScreen) {
            String reason = null;
            String status = 'Eligible';
            if (a.Merit_Value__c == null) {
                status = 'Needs Correction'; reason = 'The merit value is missing. Please correct your application.';
            } else if (pool.Minimum_Eligible__c != null && a.Merit_Value__c < pool.Minimum_Eligible__c) {
                status = 'Rejected'; reason = 'Merit ' + a.Merit_Value__c + ' is below the minimum of ' + pool.Minimum_Eligible__c + ' for this pool.';
            } else if (pool.Maximum_Eligible__c != null && a.Merit_Value__c > pool.Maximum_Eligible__c) {
                status = 'Rejected'; reason = 'Merit ' + a.Merit_Value__c + ' is above the maximum of ' + pool.Maximum_Eligible__c + ' for this pool.';
            }
            changed.add(new Application__c(Id = a.Id, Status__c = status, Reason__c = reason == null ? null : reason.left(250), Stage_Entered_At__c = now));
            if (status == 'Eligible') { eligible++; }
            else {
                if (status == 'Rejected') { rejected++; } else { correction++; }
                mails.add(new NotificationService.Request('Application', a.Id, a.Applicant__r.Email,
                    status == 'Rejected' ? 'Your CampusBridge application was not accepted' : 'Your CampusBridge application needs a correction',
                    'Dear ' + a.Applicant__r.FirstName + ',\n\n' + reason + '\n\nCampusBridge Admissions', 'SCREEN|' + a.Id + '|' + status));
            }
        }
        if (changed.isEmpty()) { return ''; }
        update changed;
        NotificationService.queue(mails);
        return ' Screening: ' + eligible + ' eligible, ' + rejected + ' rejected, ' + correction + ' need correction.';
    }

    public static String screenPool(Id poolId) {
        Admission_Pool__c pool = [SELECT Id, Minimum_Eligible__c, Maximum_Eligible__c FROM Admission_Pool__c WHERE Id = :poolId FOR UPDATE];
        String note = screen(pool);
        return String.isBlank(note) ? 'Nothing new to screen.' : note.trim();
    }
}