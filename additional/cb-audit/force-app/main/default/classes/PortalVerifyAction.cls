/** PortalVerifyAction - the finance desk's "Verify Payment" button on a Draft payment. */
public with sharing class PortalVerifyAction {
    @InvocableMethod(label='CB Verify Payment' description='Approves or rejects a student payment claim')
    public static List<PortalActions.Res> run(List<PortalActions.Req> reqs) {
        List<PortalActions.Res> out = new List<PortalActions.Res>();
        for (PortalActions.Req r : reqs) {
            PortalActions.Res x = new PortalActions.Res();
            try { x.message = PortalService.verifyClaim(r.paymentId, r.approve); x.success = true; }
            catch (Exception e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}