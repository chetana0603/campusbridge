/** EventCancelAction - the button "CB Cancel Event Registration" (on an Event Registration). Problems come back as a plain message. */
public with sharing class EventCancelAction {
    @InvocableMethod(label='CB Cancel Event Registration' description='Cancels a registration, frees the seat and promotes the waitlist')
    public static List<EventActions.Res> cancel(List<EventActions.Req> reqs) {
        List<EventActions.Res> out = new List<EventActions.Res>();
        for (EventActions.Req r : reqs) {
            EventActions.Res x = new EventActions.Res();
            try { x.message = EventService.cancel(r.registrationId); x.success = true; }
            catch (EventService.EventException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}