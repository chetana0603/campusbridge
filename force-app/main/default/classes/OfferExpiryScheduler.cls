/**
 * OfferExpiryScheduler - the hourly clock for admissions. Each hour it runs
 *   1. OfferExpiryBatch  - expire overdue offers (their seats go to the waitlist)
 *   2. AllocationBatch   - allocate seats for intakes whose application period has closed
 *   3. RosterBatch       - close intakes where every offer is settled and give the students their SRNs
 * Switch it on once with:  OfferExpiryScheduler.scheduleHourly();
 */
public with sharing class OfferExpiryScheduler implements Schedulable {
    public void execute(SchedulableContext sc) {
        Database.executeBatch(new OfferExpiryBatch(), 25);
        Database.executeBatch(new AllocationBatch(), 1);
        Database.executeBatch(new RosterBatch(), 1);
    }
    public static void scheduleHourly() {
        System.schedule('CB Offer Expiry (hourly)', '0 0 * * * ?', new OfferExpiryScheduler());
    }
}