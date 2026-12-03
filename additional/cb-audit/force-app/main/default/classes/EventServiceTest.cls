/** EventServiceTest - seats, waitlist, fees, cancellation and promotion. */
@IsTest
private class EventServiceTest {

    @TestSetup
    static void makeData() {
        insert new List<University_Event__c>{
            new University_Event__c(Capacity__c = 1, Price__c = 500, Starts_At__c = System.now().addDays(20), Status__c = 'Open'),
            new University_Event__c(Capacity__c = 5, Price__c = 0, Starts_At__c = System.now().addDays(21), Status__c = 'Open'),
            new University_Event__c(Capacity__c = 5, Price__c = 100, Starts_At__c = System.now().addDays(22), Status__c = 'Closed')};
        insert new List<Contact>{
            new Contact(FirstName = 'Eve', LastName = 'One', Email = 'ev1@example.com'),
            new Contact(FirstName = 'Eve', LastName = 'Two', Email = 'ev2@example.com'),
            new Contact(FirstName = 'Eve', LastName = 'Three', Email = 'ev3@example.com')};
    }

    private static Id paidEvent() { return [SELECT Id FROM University_Event__c WHERE Capacity__c = 1].Id; }
    private static Id freeEvent() { return [SELECT Id FROM University_Event__c WHERE Price__c = 0].Id; }
    private static Id person(String last) { return [SELECT Id FROM Contact WHERE LastName = :last].Id; }

    @IsTest
    static void aSeatIsBilledAndTheNextPersonIsWaitlisted() {
        String a = EventService.register(paidEvent(), person('One'));
        String b = EventService.register(paidEvent(), person('Two'));
        System.assert(a.contains('fee of 500'), a);
        System.assert(b.contains('waitlist'), b);
        System.assertEquals('Selected', [SELECT Status__c FROM Event_Registration__c WHERE Participant__r.LastName = 'One'].Status__c);
        System.assertEquals('Waitlisted', [SELECT Status__c FROM Event_Registration__c WHERE Participant__r.LastName = 'Two'].Status__c);
        List<Student_Charge__c> cs = [SELECT Gross_Amount__c, Category__c, Status__c FROM Student_Charge__c];
        System.assertEquals(1, cs.size(), 'Only the person with a seat is billed');
        System.assertEquals(500, cs[0].Gross_Amount__c);
        System.assertEquals('Event', cs[0].Category__c);
    }

    @IsTest
    static void registeringTwiceChangesNothing() {
        EventService.register(paidEvent(), person('One'));
        String again = EventService.register(paidEvent(), person('One'));
        System.assert(again.startsWith('Already registered'), again);
        System.assertEquals(1, [SELECT COUNT() FROM Event_Registration__c]);
        System.assertEquals(1, [SELECT COUNT() FROM Student_Charge__c]);
    }

    @IsTest
    static void aFreeEventCreatesNoCharge() {
        String r = EventService.register(freeEvent(), person('One'));
        System.assert(r.contains('free'), r);
        System.assertEquals(0, [SELECT COUNT() FROM Student_Charge__c]);
    }

    @IsTest
    static void cancellingPromotesTheWaitlistAndMovesTheBill() {
        EventService.register(paidEvent(), person('One'));
        EventService.register(paidEvent(), person('Two'));
        EventService.register(paidEvent(), person('Three'));
        Id first = [SELECT Id FROM Event_Registration__c WHERE Participant__r.LastName = 'One'].Id;
        String msg = EventService.cancel(first);
        String again = EventService.cancel(first);
        System.assert(msg.contains('unpaid fee was cancelled'), msg);
        System.assert(again.contains('already cancelled'), again);
        System.assertEquals('Selected', [SELECT Status__c FROM Event_Registration__c WHERE Participant__r.LastName = 'Two'].Status__c, 'Longest waiting gets the seat');
        System.assertEquals('Waitlisted', [SELECT Status__c FROM Event_Registration__c WHERE Participant__r.LastName = 'Three'].Status__c);
        System.assertEquals(1, [SELECT COUNT() FROM Student_Charge__c WHERE Status__c = 'Voided']);
        System.assertEquals(1, [SELECT COUNT() FROM Student_Charge__c WHERE Status__c = 'Open' AND Student__r.LastName = 'Two']);
    }

    @IsTest
    static void aPaidFeeIsNotVoidedAutomatically() {
        EventService.register(paidEvent(), person('One'));
        Student_Charge__c c = [SELECT Id FROM Student_Charge__c];
        update new Student_Charge__c(Id = c.Id, Status__c = 'Paid');
        String msg = EventService.cancel([SELECT Id FROM Event_Registration__c].Id);
        System.assert(msg.contains('refund'), msg);
        System.assertEquals('Paid', [SELECT Status__c FROM Student_Charge__c].Status__c);
    }

    @IsTest
    static void aClosedEventRefusesRegistration() {
        Id closed = [SELECT Id FROM University_Event__c WHERE Status__c = 'Closed'].Id;
        Boolean refused = false;
        try { EventService.register(closed, person('One')); } catch (EventService.EventException e) { refused = e.getMessage().contains('not open'); }
        System.assert(refused);
    }

    @IsTest
    static void theButtonActionsReturnMessages() {
        EventActions.Req r = new EventActions.Req();
        r.eventId = paidEvent();
        r.contactId = person('One');
        List<EventActions.Res> res = EventActions.register(new List<EventActions.Req>{r});
        System.assertEquals(true, res[0].success, res[0].message);
        EventActions.Req c = new EventActions.Req();
        c.registrationId = [SELECT Id FROM Event_Registration__c].Id;
        List<EventActions.Res> res2 = EventCancelAction.cancel(new List<EventActions.Req>{c});
        System.assertEquals(true, res2[0].success, res2[0].message);
    }
}