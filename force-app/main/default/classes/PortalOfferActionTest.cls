@IsTest
private class PortalOfferActionTest {
    @IsTest static void nobodySignedInHasNoOffer() {
        List<PortalOfferAction.Res> r = PortalOfferAction.lookup(new List<PortalOfferAction.Req>{ new PortalOfferAction.Req() });
        System.assertEquals(1, r.size());
        System.assertEquals(false, r[0].found);
        System.assert(r[0].message.contains('do not have an offer yet'), r[0].message);
    }
    @IsTest static void aContactWithoutOffersIsToldSo() {
        Contact c = new Contact(LastName = 'Nobody', Email = 'nobody@example.com');
        insert c;
        PortalOfferAction.Res r = PortalOfferAction.describe(c.Id);
        System.assertEquals(false, r.found);
        System.assertEquals(null, r.offerId);
    }
}