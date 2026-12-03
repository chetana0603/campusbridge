/** EventHoldTest - the payment hold: unpaid seats are released and the waitlist moves up; paid seats stay. */
@IsTest
private class EventHoldTest {

    @TestSetup
    static void makeData() {
        insert new University_Event__c(Name = 'Hold Gala', Capacity__c = 1, Price__c = 500, Starts_At__c = System.now().addDays(20), Status__c = 'Open', Fee_Hold_Seconds__c = 60);
        insert new List<Contact>{
            new Contact(FirstName = 'Hal', LastName = 'One', Email = 'h1@example.com'),
            new Contact(FirstName = 'Hal', LastName = 'Two', Email = 'h2@example.com'),
            new Contact(FirstName = 'Hal', LastName = 'Three', Email = 'h3@example.com')};
    }

    private static Id ev() { return [SELECT Id FROM University_Event__c WHERE Name = 'Hold Gala'].Id; }
    private static Id person(String last) { return [SELECT Id FROM Contact WHERE LastName = :last].Id; }
    private static Event_Registration__c reg(String last) { return [SELECT Id, Status__c, Pay_By__c FROM Event_Registration__c WHERE Participant__r.LastName = :last]; }
    private static void makeLate(String last) { update new Event_Registration__c(Id = reg(last).Id, Pay_By__c = System.now().addMinutes(-1)); }

    @IsTest
    static void theHoldIsClampedBetweenThirtySecondsAndTwentyFourHours() {
        System.assertEquals(86400, EventService.holdSeconds(new University_Event__c()));
        System.assertEquals(30, EventService.holdSeconds(new University_Event__c(Fee_Hold_Seconds__c = 5)));
        System.assertEquals(86400, EventService.holdSeconds(new University_Event__c(Fee_Hold_Seconds__c = 999999)));
        System.assertEquals(600, EventService.holdSeconds(new University_Event__c(Fee_Hold_Seconds__c = 600)));
    }

    @IsTest
    static void aSeatInsideItsHoldIsKept() {
        EventService.register(ev(), person('One'));
        System.assertEquals(0, EventService.releaseUnpaid(ev()));
        System.assertEquals('Selected', reg('One').Status__c);
        System.assert(reg('One').Pay_By__c > System.now(), 'the deadline is in the future');
    }

    @IsTest
    static void anUnpaidSeatPastItsHoldIsReleasedAndTheWaitlistMovesUp() {
        EventService.register(ev(), person('One'));
        EventService.register(ev(), person('Two'));
        makeLate('One');
        System.assertEquals(1, EventService.releaseUnpaid(ev()));
        System.assertEquals('Cancelled', reg('One').Status__c);
        System.assertEquals('Selected', reg('Two').Status__c);
        System.assert(reg('Two').Pay_By__c > System.now(), 'the next person gets their own hold');
        System.assertEquals('Voided', [SELECT Status__c FROM Student_Charge__c WHERE Student__c = :person('One')].Status__c);
        System.assertEquals('Open', [SELECT Status__c FROM Student_Charge__c WHERE Student__c = :person('Two')].Status__c);
    }

    @IsTest
    static void aPaidSeatIsNeverReleased() {
        EventService.register(ev(), person('One'));
        Student_Charge__c ch = [SELECT Id FROM Student_Charge__c WHERE Student__c = :person('One')];
        FinanceService.recordPayment(ch.Id, 500, 'Bank', 'HOLD-PAID-1');
        makeLate('One');
        System.assertEquals(0, EventService.releaseUnpaid(ev()));
        System.assertEquals('Selected', reg('One').Status__c);
    }

    @IsTest
    static void registeringAfterTheHoldReleasesTheLateSeatFirst() {
        EventService.register(ev(), person('One'));
        EventService.register(ev(), person('Two'));        // waitlisted
        makeLate('One');
        String msg = EventService.register(ev(), person('Three'));
        System.assert(msg.contains('waitlist'), msg);
        System.assertEquals('Cancelled', reg('One').Status__c);
        System.assertEquals('Selected', reg('Two').Status__c, 'the waiting person got the freed seat before the newcomer');
        System.assertEquals('Waitlisted', reg('Three').Status__c);
    }

    @IsTest
    static void theSweepJobSchedulesAndRemovesItself() {
        Test.startTest();
        EventHoldSweepJob.scheduleEvery(30);
        System.assertEquals(2, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE 'CB Event Hold Sweep%']);
        EventHoldSweepJob.removeAll();
        System.assertEquals(0, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE 'CB Event Hold Sweep%']);
        Test.stopTest();
    }
}