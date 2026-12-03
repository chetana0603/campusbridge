/** PortalClaimAction - the "I paid" button on the portal. */
public with sharing class PortalClaimAction {
    @InvocableMethod(label='CB Claim Payment' description='Saves a payment claim for the finance desk to verify')
    public static List<PortalActions.Res> run(List<PortalActions.Req> reqs) {
        List<PortalActions.Res> out = new List<PortalActions.Res>();
        for (PortalActions.Req r : reqs) {
            PortalActions.Res x = new PortalActions.Res();
            try { x.message = PortalService.claimPayment(r.chargeId, r.amount, r.method, r.receipt, r.contactId); x.success = true; }
            catch (Exception e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}