// STEP 3 of 3. Sets the password directly. No email, no verification link.
String USERNAME = 'cb.demo.applicant@mindful-bear-s0lx2i.com';
String PASSWORD = 'Demo@Campus2026';
List<User> us = [SELECT Id, Username, IsActive FROM User WHERE Username = :USERNAME LIMIT 1];
if (us.isEmpty()) { System.debug('NEW|STOP user not found, run step 2'); return; }
if (!us[0].IsActive) { System.debug('NEW|STOP that user is inactive'); return; }
System.setPassword(us[0].Id, PASSWORD);
System.debug('NEW|READY  username: ' + USERNAME + '   password: ' + PASSWORD);
