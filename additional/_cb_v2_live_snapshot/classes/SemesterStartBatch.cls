/**
 * SemesterStartBatch - starts a semester for every Active primary student, one student per transaction.
 * One student failing (for example a missing offering) never stops the others.
 * The counts are written to the debug log; Blocked students show up as Semester Enrollments with Status = Blocked.
 */
public with sharing class SemesterStartBatch implements Database.Batchable<SObject>, Database.Stateful {
    private Id termId;
    public Integer registered = 0;
    public Integer blocked = 0;
    public Integer skipped = 0;
    public List<String> problems = new List<String>();

    public SemesterStartBatch(Id termId) { this.termId = termId; }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([SELECT Id FROM Program_Enrollment__c WHERE Status__c = 'Active' AND Enrollment_type__c = 'Primary']);
    }

    public void execute(Database.BatchableContext bc, List<Program_Enrollment__c> scope) {
        for (Program_Enrollment__c pe : scope) {
            try {
                String r = SemesterService.start(pe.Id, termId);
                if (r.startsWith('Blocked')) { blocked++; }
                else if (r.startsWith('Already')) { skipped++; }
                else { registered++; }
            } catch (Exception e) {
                problems.add(pe.Id + ': ' + e.getMessage());
            }
        }
    }

    public void finish(Database.BatchableContext bc) {
        System.debug('CBSEM registered=' + registered + ' blocked=' + blocked + ' alreadyStarted=' + skipped + ' failed=' + problems.size() + ' ' + String.join(problems, ' | '));
    }
}