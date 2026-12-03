/** TransferSubmitAction - the button "CB Request Transfer" (on a Program Enrollment). Problems come back as a plain message. */
public with sharing class TransferSubmitAction {
    public class Req {
        @InvocableVariable(label='Enrollment Id') public Id enrollmentId;
        @InvocableVariable(label='Target Intake Id') public Id targetIntakeId;
        @InvocableVariable(label='Reason') public String reason;
        @InvocableVariable(label='Request Id') public Id requestId;
        @InvocableVariable(label='Decision (Approve or Reject)') public String decision;
        @InvocableVariable(label='Decision Notes') public String notes;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Request Transfer' description='Files a transfer request to another intake after checking eligibility')
    public static List<Res> submit(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try { x.message = TransferService.submit(r.enrollmentId, r.targetIntakeId, r.reason); x.success = true; }
            catch (TransferService.TransferException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}