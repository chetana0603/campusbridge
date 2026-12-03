/**
 * CaseEscalationBatch - the hourly SLA check. Open cases (New or Working) whose deadline has passed become Escalated,
 * are flagged SLA Violation = Yes and raised to High priority. Closed and already escalated cases are never touched.
 */
public with sharing class CaseEscalationBatch implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Datetime now = System.now();
        return Database.getQueryLocator([SELECT Id FROM Case WHERE Status IN ('New', 'Working') AND Due_At__c != null AND Due_At__c < :now]);
    }

    public void execute(Database.BatchableContext bc, List<Case> scope) {
        for (Case c : scope) { c.Status = 'Escalated'; c.SLAViolation__c = 'Yes'; c.Priority = 'High'; }
        update scope;
    }

    public void finish(Database.BatchableContext bc) {}
}