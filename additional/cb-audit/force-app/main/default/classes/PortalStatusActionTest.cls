@IsTest
private class PortalStatusActionTest {
    @IsTest static void nobodySignedInGetsAFriendlyMessage() {
        List<PortalStatusAction.Res> r = PortalStatusAction.status(new List<PortalStatusAction.Req>{ new PortalStatusAction.Req() });
        System.assertEquals(1, r.size());
        System.assertEquals(true, r[0].success);
        System.assert(r[0].message.contains('Nothing to show yet'), r[0].message);
    }
    @IsTest static void aContactWithoutApplicationsIsToldToApply() {
        Contact c = new Contact(LastName = 'Nobody', Email = 'nobody@example.com');
        insert c;
        System.assert(PortalStatusAction.describe(c.Id).contains('not applied yet'));
    }
}