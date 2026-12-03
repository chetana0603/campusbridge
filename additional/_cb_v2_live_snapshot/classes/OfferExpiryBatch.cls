/**
 * OfferExpiryBatch - finds offers nobody answered in time and expires them, so the seat goes to the next waitlisted person.
 * Run by OfferExpiryScheduler every hour; processes 25 offers at a time.
 */
public with sharing class OfferExpiryBatch implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Datetime now = System.now();
        return Database.getQueryLocator([SELECT Id FROM Admission_Offer__c
            WHERE (Status__c = 'Issued' AND Accept_By__c < :now) OR (Status__c = 'Accepted' AND Enroll_By__c < :now)]);
    }

    public void execute(Database.BatchableContext bc, List<Admission_Offer__c> scope) {
        AdmissionService.expire(new Map<Id, Admission_Offer__c>(scope).keySet());
    }

    public void finish(Database.BatchableContext bc) {}
}