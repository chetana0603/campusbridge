/**
 * StudentSummaryPortal - the summary card on the portal Home page.
 * 1. Finds the Contact of the logged-in portal user (never anyone else's).
 * 2. Builds the same summary staff see, reading in system mode, because a portal user's sharing only covers a few objects.
 * 3. Safe because the only Contact it can ever read is the person's own.
 */
public without sharing class StudentSummaryPortal {
    @AuraEnabled(cacheable=true)
    public static StudentSummaryService.Summary getMine() {
        Id cid = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId()].ContactId;
        if (cid == null) { throw new AuraHandledException('This card shows a student\'s own summary. Please sign in as a student.'); }
        return StudentSummaryService.forContact(cid);
    }
}