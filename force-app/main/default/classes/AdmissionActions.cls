/**
 * AdmissionActions - thin buttons that Flows call. Flows only collect input; all the rules stay in the services.
 */
public with sharing class AdmissionActions {

    public class Req {
        @InvocableVariable(label='Record Id' required=true) public Id recordId;
        @InvocableVariable(label='Decision (Accept or Decline)') public String decision;
    }
    public class Res {
        @InvocableVariable public String message;
    }

    @InvocableMethod(label='CB Allocate Seats' description='Pass an Admission Pool Id')
    public static List<Res> allocate(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res(); x.message = AdmissionService.allocate(r.recordId); out.add(x);
        }
        return out;
    }
}