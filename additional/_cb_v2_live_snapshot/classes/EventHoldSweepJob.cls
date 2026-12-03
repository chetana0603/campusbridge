/**
 * EventHoldSweepJob - gives back seats whose fee was not paid within the hold.
 * 1. Runs EventService.releaseUnpaid for every event; the waitlist is promoted automatically.
 * 2. Salesforce schedules by the minute only through separate jobs, so EventHoldSweepJob.scheduleEvery(5) creates one job per 5 minutes.
 * 3. Registering for an event also releases that event's late seats first, so a waiting person never waits on the timer.
 * 4. Remove all with EventHoldSweepJob.removeAll(). Start with EventHoldSweepJob.scheduleEvery(5).
 */
public with sharing class EventHoldSweepJob implements Schedulable {

    public void execute(SchedulableContext sc) { EventService.releaseUnpaid(null); }

    public static void scheduleEvery(Integer minutes) {
        Integer step = (minutes == null || minutes < 1) ? 5 : Math.min(minutes, 60);
        removeAll();
        for (Integer m = 0; m < 60; m += step) {
            System.schedule('CB Event Hold Sweep :' + String.valueOf(m).leftPad(2, '0'), '0 ' + m + ' * * * ?', new EventHoldSweepJob());
        }
    }

    public static void removeAll() {
        for (CronTrigger ct : [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name LIKE 'CB Event Hold Sweep%']) { System.abortJob(ct.Id); }
    }
}