/** EventApprovalAction - the "CB Event Approval" button: Submit (coordinator), Approve or Reject (Dean). */
public with sharing class EventApprovalAction {
    public class Req {
        @InvocableVariable(label='Event Id' required=true) public Id eventId;
        @InvocableVariable(label='Step (Submit, Approve or Reject)' required=true) public String step;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Event Approval' description='Submit an event for approval, or approve or reject it')
    public static List<Res> run(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try {
                if (r.step == 'Submit') { x.message = EventApprovalService.submit(r.eventId); }
                else if (r.step == 'Approve') { x.message = EventApprovalService.decide(r.eventId, true); }
                else if (r.step == 'Reject') { x.message = EventApprovalService.decide(r.eventId, false); }
                else { throw new EventApprovalService.ApprovalException('Step must be Submit, Approve or Reject.'); }
                x.success = true;
            } catch (EventApprovalService.ApprovalException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}