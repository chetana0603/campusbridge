// Hands every section the three students attend to the Faculty user (so Faculty can see them and take attendance live).
List<String> names = new List<String>{'Aditi Rao','Bhavna Iyer','Charan Reddy'};
Set<Id> offIds = new Set<Id>();
for (Course_Registration__c r : [SELECT Offering__c FROM Course_Registration__c WHERE Offering__c != null AND Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name IN :names]) { offIds.add(r.Offering__c); }
List<PermissionSetAssignment> fac = [SELECT AssigneeId, Assignee.Username FROM PermissionSetAssignment WHERE PermissionSet.Name LIKE '%Faculty%' AND Assignee.IsActive = true AND AssigneeId != :UserInfo.getUserId() LIMIT 1];
if (fac.isEmpty()) { System.debug('SEED|no separate Faculty user found'); return; }
List<Course_Offering__c> offs = [SELECT Id FROM Course_Offering__c WHERE Id IN :offIds];
for (Course_Offering__c o : offs) { o.Instructor__c = fac[0].AssigneeId; }
update offs;
System.debug('SEED|' + offs.size() + ' sections handed to ' + fac[0].Assignee.Username);
