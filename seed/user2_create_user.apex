// STEP 2 of 3. Creates the portal User for that Contact, with the welcome email suppressed,
// and gives it the applicant permission sets. Run this AFTER step 1 (separate transaction: mixed DML).
String EMAIL    = 'cb.demo.applicant@example.com';          // must match step 1
String USERNAME = 'cb.demo.applicant@mindful-bear-s0lx2i.com';
String ALIAS    = 'cbdemo';

List<Contact> cs = [SELECT Id, FirstName, LastName, Email FROM Contact WHERE Email = :EMAIL LIMIT 1];
if (cs.isEmpty()) { System.debug('NEW|STOP run step 1 first'); return; }
Contact c = cs[0];
if ([SELECT COUNT() FROM User WHERE ContactId = :c.Id] > 0) { System.debug('NEW|a user already exists for that contact'); return; }

// copy the profile from an existing applicant portal user, so licence and profile always match
List<User> model = [SELECT ProfileId, Profile.Name, TimeZoneSidKey, LocaleSidKey, EmailEncodingKey, LanguageLocaleKey
    FROM User WHERE ContactId != null ORDER BY CreatedDate LIMIT 1];
if (model.isEmpty()) { System.debug('NEW|STOP no existing portal user to copy the profile from'); return; }
System.debug('NEW|using profile: ' + model[0].Profile.Name);

User u = new User(
    ContactId = c.Id, ProfileId = model[0].ProfileId, Username = USERNAME, Email = c.Email,
    FirstName = c.FirstName, LastName = c.LastName, Alias = ALIAS,
    CommunityNickname = ALIAS + String.valueOf(Math.mod(Crypto.getRandomInteger(), 9000) + 1000),
    TimeZoneSidKey = model[0].TimeZoneSidKey, LocaleSidKey = model[0].LocaleSidKey,
    EmailEncodingKey = model[0].EmailEncodingKey, LanguageLocaleKey = model[0].LanguageLocaleKey,
    IsActive = true);

// suppress the "welcome to the community" email entirely
Database.DMLOptions dmo = new Database.DMLOptions();
dmo.EmailHeader.triggerUserEmail = false;
u.setOptions(dmo);

Database.SaveResult r = Database.insert(u, false);
if (!r.isSuccess()) {
    System.debug('NEW|USER NOT CREATED: ' + r.getErrors()[0].getStatusCode() + ' :: ' + r.getErrors()[0].getMessage());
    System.debug('NEW|if it mentions licences, deactivate a portal user and run this again');
    return;
}
System.debug('NEW|user created: ' + r.getId() + '  username ' + USERNAME);

List<String> want = new List<String>{'CB_Applicant', 'CB_Portal_Extras', 'CB_Person_Details', 'CB_Portal_Home'};
Set<Id> have = new Set<Id>();
for (PermissionSetAssignment a : [SELECT PermissionSetId FROM PermissionSetAssignment WHERE AssigneeId = :r.getId()]) { have.add(a.PermissionSetId); }
List<PermissionSetAssignment> add = new List<PermissionSetAssignment>();
for (PermissionSet p : [SELECT Id, Name FROM PermissionSet WHERE Name IN :want]) {
    if (!have.contains(p.Id)) { add.add(new PermissionSetAssignment(AssigneeId = r.getId(), PermissionSetId = p.Id)); }
}
for (Database.SaveResult sr : Database.insert(add, false)) { if (!sr.isSuccess()) System.debug('NEW|permset failed: ' + sr.getErrors()[0].getMessage()); }
System.debug('NEW|permission sets assigned: ' + add.size());
System.debug('NEW|next: run user3_set_password.apex');
