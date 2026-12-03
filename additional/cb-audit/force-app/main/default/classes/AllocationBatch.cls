/**
 * AllocationBatch - allocates seats automatically once an intake's application period is over.
 * Looks at pools whose intake has Applications_Close__c in the past and is still Open / Offers In Progress,
 * calls AdmissionService.allocate for each (safe to repeat), and marks the intake "Offers In Progress".
 * Runs one pool at a time so each allocation has its own limits.
 */
public with sharing class AllocationBatch implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Datetime now = System.now();
        return Database.getQueryLocator([SELECT Id, Program_Intake__c FROM Admission_Pool__c
            WHERE Program_Intake__r.Applications_Close__c != null
              AND Program_Intake__r.Applications_Close__c < :now
              AND Program_Intake__r.Status__c IN ('Open', 'Offers In Progress')]);
    }

    public void execute(Database.BatchableContext bc, List<Admission_Pool__c> scope) {
        Set<Id> intakeIds = new Set<Id>();
        for (Admission_Pool__c p : scope) {
            AdmissionService.allocate(p.Id);
            intakeIds.add(p.Program_Intake__c);
        }
        List<Program_Intake__c> intakes = [SELECT Id FROM Program_Intake__c WHERE Id IN :intakeIds AND Status__c = 'Open'];
        for (Program_Intake__c i : intakes) { i.Status__c = 'Offers In Progress'; }
        update intakes;
    }

    public void finish(Database.BatchableContext bc) {}
}