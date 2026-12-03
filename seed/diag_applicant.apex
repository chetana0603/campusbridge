// DIAG: why can't the applicant insert an Application? Run as admin. Read lines starting DIAG|
List<User> us = [SELECT Id, Username, IsActive, ContactId, Contact.Name, Profile.Name
    FROM User WHERE ContactId != null AND IsActive = true ORDER BY Username];
System.debug('DIAG|--- active portal users ---');
for (User u : us) {
    List<String> ps = new List<String>();
    for (PermissionSetAssignment a : [SELECT PermissionSet.Name FROM PermissionSetAssignment WHERE AssigneeId = :u.Id]) {
        if (a.PermissionSet.Name.startsWith('CB')) ps.add(a.PermissionSet.Name);
    }
    Integer enr = [SELECT COUNT() FROM Program_Enrollment__c WHERE Student__c = :u.ContactId];
    System.debug('DIAG|' + u.Username + ' | contact=' + u.Contact.Name + ' | profile=' + u.Profile.Name + ' | enrolments=' + enr + ' | sets=' + String.join(ps, ','));
}
// the applicant we care about
List<User> ro = [SELECT Id, Username, ContactId FROM User WHERE Username LIKE 'cb.rohan.applicant%' AND IsActive = true LIMIT 1];
if (ro.isEmpty()) { System.debug('DIAG|STOP Rohan user not active'); return; }
User rohan = ro[0];
// an open pool to apply to
List<Admission_Pool__c> pools = [SELECT Id, Name, Program_Intake__r.Intake_Code__c, Program_Intake__r.Status__c,
    Program_Intake__r.Applications_Open__c, Program_Intake__r.Applications_Close__c, Capacity__c, Minimum_Eligible__c, Maximum_Eligible__c
    FROM Admission_Pool__c WHERE Program_Intake__r.Status__c = 'Open'];
System.debug('DIAG|--- open pools: ' + pools.size() + ' ---');
Datetime now = System.now();
for (Admission_Pool__c p : pools) {
    Boolean openNow = (p.Program_Intake__r.Applications_Open__c == null || p.Program_Intake__r.Applications_Open__c <= now)
        && (p.Program_Intake__r.Applications_Close__c == null || p.Program_Intake__r.Applications_Close__c > now);
    System.debug('DIAG|pool ' + p.Program_Intake__r.Intake_Code__c + ' cap=' + p.Capacity__c + ' merit ' + p.Minimum_Eligible__c + '-' + p.Maximum_Eligible__c + ' acceptingNow=' + openNow);
}
System.runAs(rohan) {
    System.debug('DIAG|--- as Rohan ---');
    System.debug('DIAG|Application createable=' + Application__c.SObjectType.getDescribe().isCreateable()
        + ' Contact updateable=' + Contact.SObjectType.getDescribe().isUpdateable()
        + ' Pool readable=' + Admission_Pool__c.SObjectType.getDescribe().isAccessible());
    System.debug('DIAG|field createable: Pool__c=' + Application__c.Pool__c.getDescribe().isCreateable()
        + ' Applicant__c=' + Application__c.Applicant__c.getDescribe().isCreateable()
        + ' Status__c=' + Application__c.Status__c.getDescribe().isCreateable()
        + ' Merit_Value__c=' + Application__c.Merit_Value__c.getDescribe().isCreateable()
        + ' Application_Key__c=' + Application__c.Application_Key__c.getDescribe().isCreateable()
        + ' Submitted_At__c=' + Application__c.Submitted_At__c.getDescribe().isCreateable()
        + ' Stage_Entered_At__c=' + Application__c.Stage_Entered_At__c.getDescribe().isCreateable());
    if (!pools.isEmpty()) {
        try {
            String msg = PortalService.submitApplication(pools[0].Id, 85, null);
            System.debug('DIAG|SUBMIT OK: ' + msg);
        } catch (Exception e) {
            System.debug('DIAG|SUBMIT FAILED: ' + e.getTypeName() + ' :: ' + e.getMessage());
        }
    }
}
System.debug('DIAG|done');
