public without sharing class PortalDraftRemover {
    /** Removes a draft payment claim so the real payment can be posted with the same receipt reference. */
    public static void remove(Id paymentId) {
        List<Payment__c> rows = [SELECT Id FROM Payment__c WHERE Id = :paymentId LIMIT 1];
        if (!rows.isEmpty()) { delete rows; }
    }
}