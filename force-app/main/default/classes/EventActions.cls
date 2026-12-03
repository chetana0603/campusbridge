/** EventActions - the button "CB Register For Event" (on a Contact). Problems come back as a plain message. */
public with sharing class EventActions {
    public class Req {
        @InvocableVariable(label='Event Id') public Id eventId;
        @InvocableVariable(label='Participant (Contact) Id') public Id contactId;
        @InvocableVariable(label='Registration Id') public Id registrationId;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Register For Event' description='Registers a person for an event: a seat, or a place on the waitlist')
    public static List<Res> register(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try { x.message = EventService.register(r.eventId, r.contactId); x.success = true; }
            catch (EventService.EventException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}