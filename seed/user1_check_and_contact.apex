// STEP 1 of 3. Creates a new portal Account and Contact for a demo applicant.
// It only INSERTS. No existing record is changed.
String FIRST = 'Nikhil';
String LAST  = 'Sharma';
String EMAIL = 'cb.demo.applicant@example.com';   // never receives mail; password is set in step 3

for (UserLicense l : [SELECT Name, TotalLicenses, UsedLicenses FROM UserLicense WHERE Name LIKE 'Customer Community%']) {
    System.debug('NEW|licence ' + l.Name + ': ' + l.UsedLicenses + '/' + l.TotalLicenses + ' used, ' + (l.TotalLicenses - l.UsedLicenses) + ' free');
}

List<Contact> ex = [SELECT Id, Name, AccountId FROM Contact WHERE Email = :EMAIL LIMIT 1];
if (!ex.isEmpty()) { System.debug('NEW|contact already exists: ' + ex[0].Id + ' ' + ex[0].Name + ' — go to step 2'); return; }

// copy the owner from an existing portal account: that owner already has the Role a community user needs
List<Contact> sample = [SELECT AccountId, Account.Name, Account.OwnerId, Account.Owner.Name, Account.Owner.UserRoleId
    FROM Contact WHERE Id IN (SELECT ContactId FROM User WHERE ContactId != null) AND AccountId != null
    ORDER BY CreatedDate LIMIT 1];
if (sample.isEmpty()) { System.debug('NEW|STOP no existing portal account to copy from'); return; }
System.debug('NEW|model account: ' + sample[0].Account.Name + ' owned by ' + sample[0].Account.Owner.Name
    + ' (role ' + (sample[0].Account.Owner.UserRoleId == null ? 'NONE — this will block Enable Customer User' : 'set') + ')');

Account a = new Account(Name = FIRST + ' ' + LAST + ' (Portal)', OwnerId = sample[0].Account.OwnerId);
insert a;
Contact c = new Contact(FirstName = FIRST, LastName = LAST, Email = EMAIL, AccountId = a.Id);
insert c;
System.debug('NEW|account created: ' + a.Id + '  ' + a.Name);
System.debug('NEW|contact created: ' + c.Id + '  ' + FIRST + ' ' + LAST);
System.debug('NEW|next: run user2_create_user.apex');
