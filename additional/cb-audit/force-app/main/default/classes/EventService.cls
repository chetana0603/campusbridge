/**
 * EventService - event registration with seats, a waitlist and fees.
 * 1. register(): the event must be Open and not started; a seat makes the registration Selected, a full event makes it Waitlisted (first come, first served).
 * 2. A paid event bills the student automatically the moment they get a seat (an Event charge on the Finance side); free events create no charge.
 * 3. cancel(): frees the seat, voids the fee if it is still unpaid, and promotes the longest-waiting person (they get the seat, the bill and an email).
 * 4. A fee that was already paid is never touched automatically; the message tells finance to refund it.
 * 5. Both are repeat-safe: registering twice or cancelling twice changes nothing the second time.
 * 6. Fee hold: a paid seat must be paid within the event's hold (30 seconds to 24 hours, default 24 hours); releaseUnpaid() then removes the registration and promotes the waitlist.
 */
public with sharing class EventService {

    public class EventException extends Exception {}

    public static String register(Id eventId, Id contactId) {
        List<University_Event__c> locked = [SELECT Id FROM University_Event__c WHERE Id = :eventId FOR UPDATE];   // two people cannot take the last seat
        if (locked.isEmpty()) { throw new EventException('Event not found.'); }
        University_Event__c ev = [SELECT Id, Name, Status__c, Capacity__c, Price__c, Starts_At__c, Fee_Hold_Seconds__c FROM University_Event__c WHERE Id = :eventId];
        List<Contact> people = [SELECT Id, FirstName, Email FROM Contact WHERE Id = :contactId];
        if (people.isEmpty()) { throw new EventException('Participant not found.'); }
        Contact person = people[0];
        if (ev.Status__c != 'Open') { throw new EventException('Registration is not open for ' + ev.Name + ' (status: ' + ev.Status__c + ').'); }
        if (ev.Starts_At__c <= System.now()) { throw new EventException(ev.Name + ' has already started.'); }

        releaseUnpaid(eventId);        // seats held by people who did not pay in time go back first
        String key = eventId + '|' + contactId;
        List<Event_Registration__c> same = [SELECT Id, Status__c FROM Event_Registration__c WHERE Registration_Key__c = :key];
        if (!same.isEmpty()) { return 'Already registered for ' + ev.Name + ' (' + same[0].Status__c + ').'; }

        Integer selected = [SELECT COUNT() FROM Event_Registration__c WHERE Event__c = :eventId AND Status__c = 'Selected'];
        Boolean seat = ev.Capacity__c == null || selected < ev.Capacity__c;
        Event_Registration__c r = new Event_Registration__c(Event__c = eventId, Participant__c = contactId,
            Status__c = seat ? 'Selected' : 'Waitlisted', Submitted_At__c = System.now(), Registration_Key__c = key);
        insert r;
        if (seat) {
            Boolean billed = bill(r, ev);
            tell(person, r, 'SEL', 'You are registered for ' + ev.Name,
                'You have a seat at ' + ev.Name + ' on ' + ev.Starts_At__c.format('dd MMM yyyy HH:mm') + '.' + (billed ? ' A fee of ' + ev.Price__c + ' has been added to your charges.' : ''));
            return 'Registered for ' + ev.Name + '.' + (billed ? ' A fee of ' + ev.Price__c + ' has been added to your charges.' : ' It is free.');
        }
        Integer position = [SELECT COUNT() FROM Event_Registration__c WHERE Event__c = :eventId AND Status__c = 'Waitlisted'];
        tell(person, r, 'WAIT', 'You are on the waitlist for ' + ev.Name, 'The event is full. You are number ' + position + ' on the waitlist and will be emailed if a seat opens.');
        return ev.Name + ' is full. You are number ' + position + ' on the waitlist.';
    }

    public static String cancel(Id registrationId) {
        List<Event_Registration__c> rows = [SELECT Id, Status__c, Event__c, Participant__c FROM Event_Registration__c WHERE Id = :registrationId FOR UPDATE];
        if (rows.isEmpty()) { throw new EventException('Registration not found.'); }
        Event_Registration__c r = rows[0];
        if (r.Status__c == 'Cancelled') { return 'This registration is already cancelled.'; }
        List<University_Event__c> locked = [SELECT Id FROM University_Event__c WHERE Id = :r.Event__c FOR UPDATE];
        University_Event__c ev = [SELECT Id, Name, Capacity__c, Price__c, Starts_At__c, Fee_Hold_Seconds__c FROM University_Event__c WHERE Id = :r.Event__c];
        if (ev.Starts_At__c <= System.now()) { throw new EventException(ev.Name + ' has already started, so the registration cannot be cancelled.'); }

        Boolean hadSeat = r.Status__c == 'Selected';
        update new Event_Registration__c(Id = r.Id, Status__c = 'Cancelled', Registration_Key__c = null);

        String msg = 'Registration for ' + ev.Name + ' cancelled.';
        List<Student_Charge__c> charges = [SELECT Id, Status__c FROM Student_Charge__c WHERE Event_Registration__c = :r.Id AND Status__c != 'Voided'];
        List<Student_Charge__c> toVoid = new List<Student_Charge__c>();
        for (Student_Charge__c c : charges) {
            if (c.Status__c == 'Open') { toVoid.add(new Student_Charge__c(Id = c.Id, Status__c = 'Voided')); }
            else { msg += ' The fee was already paid (fully or partly), so finance must refund it.'; }
        }
        update toVoid;
        if (!toVoid.isEmpty()) { msg += ' The unpaid fee was cancelled.'; }

        if (hadSeat) {
            List<Event_Registration__c> next = [SELECT Id, Participant__c FROM Event_Registration__c
                                                WHERE Event__c = :ev.Id AND Status__c = 'Waitlisted' ORDER BY Submitted_At__c ASC LIMIT 1];
            if (!next.isEmpty()) {
                Event_Registration__c n = next[0];
                update new Event_Registration__c(Id = n.Id, Status__c = 'Selected');
                Boolean billed = bill(n, ev);
                Contact p = [SELECT Id, FirstName, Email FROM Contact WHERE Id = :n.Participant__c];
                tell(p, n, 'PROMOTE', 'A seat opened up for ' + ev.Name,
                    'Good news: a seat opened up and you are now registered for ' + ev.Name + '.' + (billed ? ' A fee of ' + ev.Price__c + ' has been added to your charges.' : ''));
                msg += ' The next person on the waitlist now has the seat.';
            }
        }
        return msg;
    }

    /** Adds the event fee to the participant's charges. Returns true when a fee was created. */
    private static Boolean bill(Event_Registration__c r, University_Event__c ev) {
        if (ev.Price__c == null || ev.Price__c <= 0) { return false; }
        String key = 'EVT|' + r.Id;
        if ([SELECT COUNT() FROM Student_Charge__c WHERE Charge_Key__c = :key] > 0) { return true; }
        Date due = ev.Starts_At__c.date().addDays(-1);
        if (due < Date.today()) { due = Date.today(); }
        insert new Student_Charge__c(Student__c = r.Participant__c, Category__c = 'Event', Event_Registration__c = r.Id,
            Gross_Amount__c = ev.Price__c, Discount_Amount__c = 0, Due_Date__c = due, Status__c = 'Open', Charge_Key__c = key);
        update new Event_Registration__c(Id = r.Id, Pay_By__c = System.now().addSeconds(holdSeconds(ev)));
        return true;
    }

    /** How long a paid seat is held for payment: 30 seconds to 24 hours, 24 hours when the event does not say. */
    public static Integer holdSeconds(University_Event__c ev) {
        Integer s = ev.Fee_Hold_Seconds__c == null ? 86400 : Integer.valueOf(ev.Fee_Hold_Seconds__c);
        return Math.min(86400, Math.max(30, s));
    }

    /**
     * Removes seats whose fee was not paid in time (nothing received at all). The waitlist is promoted by cancel().
     * Pass an event Id to check one event, or null to check every event. Returns how many seats were released.
     */
    public static Integer releaseUnpaid(Id eventIdOrNull) {
        Datetime now = System.now();
        List<Event_Registration__c> late = eventIdOrNull == null
            ? [SELECT Id, Participant__c, Event__r.Name FROM Event_Registration__c WHERE Status__c = 'Selected' AND Pay_By__c != null AND Pay_By__c < :now ORDER BY Pay_By__c LIMIT 20]
            : [SELECT Id, Participant__c, Event__r.Name FROM Event_Registration__c WHERE Event__c = :eventIdOrNull AND Status__c = 'Selected' AND Pay_By__c != null AND Pay_By__c < :now ORDER BY Pay_By__c LIMIT 20];
        Integer released = 0;
        for (Event_Registration__c r : late) {
            Integer open = [SELECT COUNT() FROM Student_Charge__c WHERE Event_Registration__c = :r.Id AND Status__c = 'Open'];
            if (open == 0) { continue; }                      // paid, part paid, or free: not ours to remove
            try {
                cancel(r.Id);
                released++;
                Contact p = [SELECT Id, FirstName, Email FROM Contact WHERE Id = :r.Participant__c];
                tell(p, r, 'HOLD', 'Your seat for ' + r.Event__r.Name + ' was released',
                    'You did not pay the fee in time, so your registration was removed and the seat went to the next person. You can register again if seats are free.');
            } catch (EventException e) { /* the event already started - leave it for the organisers */ }
        }
        return released;
    }

    private static void tell(Contact person, Event_Registration__c r, String code, String subject, String body) {
        if (person.Email == null) { return; }
        NotificationService.queueOne(new NotificationService.Request('Event', person.Id, person.Email, subject,
            'Hello ' + person.FirstName + ',\n\n' + body, 'EVT|' + r.Id + '|' + code));
    }
}