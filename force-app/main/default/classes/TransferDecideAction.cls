/** TransferDecideAction - the button "CB Decide Transfer" (on a Program Change Request): Approve or Reject. */
public with sharing class TransferDecideAction {
    @InvocableMethod(label='CB Decide Transfer' description='Approves or rejects a pending transfer request')
    public static List<TransferSubmitAction.Res> decide(List<TransferSubmitAction.Req> reqs) {
        List<TransferSubmitAction.Res> out = new List<TransferSubmitAction.Res>();
        for (TransferSubmitAction.Req r : reqs) {
            TransferSubmitAction.Res x = new TransferSubmitAction.Res();
            try {
                if (r.decision == 'Approve') { x.message = TransferService.approve(r.requestId, r.notes); }
                else if (r.decision == 'Reject') { x.message = TransferService.reject(r.requestId, r.notes); }
                else { throw new TransferService.TransferException('Please choose Approve or Reject.'); }
                x.success = true;
            } catch (TransferService.TransferException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}