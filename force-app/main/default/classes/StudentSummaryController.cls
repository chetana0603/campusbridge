/** StudentSummaryController - lets the summary card (LWC) read the summary for the Contact it is placed on. */
public with sharing class StudentSummaryController {
    @AuraEnabled(cacheable=true)
    public static StudentSummaryService.Summary getSummary(Id recordId) {
        return StudentSummaryService.forContact(recordId);
    }
}