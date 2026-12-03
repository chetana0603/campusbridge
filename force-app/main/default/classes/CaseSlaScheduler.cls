/** CaseSlaScheduler - hourly clock for case escalation. Switch it on once with:  CaseSlaScheduler.scheduleHourly(); */
public with sharing class CaseSlaScheduler implements Schedulable {
    public void execute(SchedulableContext sc) { Database.executeBatch(new CaseEscalationBatch(), 100); }
    public static void scheduleHourly() { System.schedule('CB Case SLA (hourly)', '0 30 * * * ?', new CaseSlaScheduler()); }
}