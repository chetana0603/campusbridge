/**
 * RosterBatch - the hourly check that closes finished intakes.
 * Looks at intakes in "Offers In Progress" whose roster is not finalized and asks RosterService to finalize each one when it is ready.
 * One intake per run, so each has its own limits.
 */
public with sharing class RosterBatch implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([SELECT Id FROM Program_Intake__c WHERE Status__c = 'Offers In Progress' AND Roster_Finalized_At__c = null]);
    }

    public void execute(Database.BatchableContext bc, List<Program_Intake__c> scope) {
        for (Program_Intake__c i : scope) { RosterService.finalizeIfDone(i.Id); }
    }

    public void finish(Database.BatchableContext bc) {}
}