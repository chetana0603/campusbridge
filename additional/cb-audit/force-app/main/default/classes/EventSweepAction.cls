/** EventSweepAction - "CB Release Unpaid Event Seats": the same sweep, on demand (handy for the demo with a 30-second hold). */
public with sharing class EventSweepAction {
    public class Req { @InvocableVariable(label='Event Id (blank = all events)') public Id eventId; }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }
    @InvocableMethod(label='CB Release Unpaid Event Seats' description='Removes event seats whose fee was not paid within the hold')
    public static List<Res> run(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            Integer n = EventService.releaseUnpaid(r.eventId);
            x.message = n == 0 ? 'No unpaid seats were past their hold.' : n + ' unpaid seat(s) released; waiting people were moved up.';
            x.success = true;
            out.add(x);
        }
        return out;
    }
}