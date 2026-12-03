public without sharing class AdmissionRespondAction {
    @InvocableMethod(label='CB Respond To Offer' description='Pass an Admission Offer Id and Decision = Accept or Decline')
    public static List<AdmissionActions.Res> respond(List<AdmissionActions.Req> reqs) {
        List<AdmissionActions.Res> out = new List<AdmissionActions.Res>();
        Id myContact = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId()].ContactId;
        for (AdmissionActions.Req r : reqs) {
            if (r.decision != 'Accept' && r.decision != 'Decline') { throw new AdmissionService.AdmissionException('Decision must be Accept or Decline.'); }
            if (myContact != null) {
                // Portal applicant: answer her own open offer, found the same way the Offers page found it
                PortalOfferAction.Res mine = PortalOfferAction.describe(myContact);
                if (!mine.found || mine.offerId == null) { throw new AdmissionService.AdmissionException('You have no open offer to answer.'); }
                if (r.decision == 'Accept') { PortalOfferAccept.accept(mine.offerId, myContact); }
                else { PortalOfferAccept.decline(mine.offerId, myContact); }
            } else {
                if (r.decision == 'Accept') { AdmissionService.accept(r.recordId); }
                else { AdmissionService.decline(r.recordId); }
            }
            AdmissionActions.Res x = new AdmissionActions.Res();
            x.message = r.decision == 'Accept' ? 'Offer accepted. Please complete enrollment before the deadline in your email.' : 'Offer declined. The seat has been released.';
            out.add(x);
        }
        return out;
    }
}