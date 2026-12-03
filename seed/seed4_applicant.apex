// SEED 4: new programme + intake for the applicant story, 3 competing applicants, and the applicant login.
List<Department__c> deps = [SELECT Id FROM Department__c WHERE Active__c = true LIMIT 1];
List<Campus__c> camps = [SELECT Id FROM Campus__c WHERE Active__c = true LIMIT 1];
if (deps.isEmpty() || camps.isEmpty()) { System.debug('SEED|STOP need one active Department and Campus'); return; }
Id deptId = deps[0].Id; Id campusId = camps[0].Id;

List<Program__c> ps = [SELECT Id FROM Program__c WHERE Code__c = 'BDS'];
Program__c prog = ps.isEmpty() ? new Program__c(Name = 'B.Sc Data Science', Code__c = 'BDS', Department__c = deptId, Level__c = 'UG', Duration_Semester__c = 6, Active__c = true) : ps[0];
if (ps.isEmpty()) { insert prog; }
List<Curriculum_Version__c> cs = [SELECT Id FROM Curriculum_Version__c WHERE Version_Key__c = 'BDS|V1'];
Curriculum_Version__c cur = cs.isEmpty() ? new Curriculum_Version__c(Name = 'B.Sc Data Science 2027', Program__c = prog.Id, Version_Code__c = 'V1',
    Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'BDS|V1') : cs[0];
if (cs.isEmpty()) { insert cur; }
if ([SELECT COUNT() FROM Curriculum_Item__c WHERE Curriculum__c = :cur.Id] == 0) {
    List<String> cn = new List<String>{'Statistics for Data Science','Python Programming','Linear Algebra','Database Systems'};
    for (Integer i = 0; i < 4; i++) {
        Course__c c = new Course__c(Name = cn[i], Department__c = deptId, Active__c = true, Code__c = 'DS10' + (i + 1), Scheme_Year__c = 2027, Code_Credit_Digit__c = 4, Subject_Key__c = 'BDS-' + i);
        insert c;
        insert new Curriculum_Item__c(Curriculum__c = cur.Id, Course__c = c.Id, Credits__c = 4, Semester_No__c = 1, Slot_Code__c = 'D1-' + (i + 1), Slot_Type__c = 'Core', Item_Key__c = 'BDS|D1-' + (i + 1));
    }
}
if ([SELECT COUNT() FROM Fee_Schedule__c WHERE Curriculum__c = :cur.Id AND Category__c = 'Tuition'] == 0) {
    insert new Fee_Schedule__c(Amount__c = 85000, Category__c = 'Tuition', Curriculum__c = cur.Id, Semester_No__c = 1, Status__c = 'Published', Valid_From__c = Date.today().addDays(-30));
}
List<Program_Intake__c> is = [SELECT Id FROM Program_Intake__c WHERE Intake_Code__c = 'BDS-2027'];
Program_Intake__c intake = is.isEmpty() ? new Program_Intake__c(Name = 'B.Sc Data Science 2027', Curriculum__c = cur.Id, Campus__c = campusId, Entry_Year__c = 2027,
    Intake_Code__c = 'BDS-2027', Capacity__c = 30, Status__c = 'Open') : is[0];
intake.Applications_Open__c = System.now().addDays(-1);
intake.Applications_Close__c = System.now().addDays(90);
upsert intake;
List<Admission_Pool__c> pls = [SELECT Id FROM Admission_Pool__c WHERE Pool_Key__c = 'BDS-GEN-2027'];
Admission_Pool__c pool = pls.isEmpty() ? new Admission_Pool__c(Program_Intake__c = intake.Id, Route_Code__c = 'GEN', Capacity__c = 3, Ranking_Direction__c = 'Higher First',
    Minimum_Eligible__c = 50, Maximum_Eligible__c = 100, Pool_Key__c = 'BDS-GEN-2027') : pls[0];
if (pls.isEmpty()) { insert pool; }

// three competing applicants, already verified, so Allocate Seats shows a ranking and a waitlist
String[] fn = new String[]{'Meera','Karthik','Divya'}; String[] ln = new String[]{'Nair','Subramanian','Menon'}; Decimal[] merit = new Decimal[]{95, 88, 70};
for (Integer i = 0; i < 3; i++) {
    String em = fn[i].toLowerCase() + '.demo@example.com';
    List<Contact> ex = [SELECT Id FROM Contact WHERE Email = :em LIMIT 1];
    Contact c = ex.isEmpty() ? new Contact(FirstName = fn[i], LastName = ln[i], Email = em) : ex[0];
    if (ex.isEmpty()) { insert c; }
    String key = c.Id + '-' + intake.Id;
    if ([SELECT COUNT() FROM Application__c WHERE Application_Key__c = :key] == 0) {
        insert new Application__c(Pool__c = pool.Id, Applicant__c = c.Id, Merit_Value__c = merit[i], Evidence_Verified__c = true, Status__c = 'Eligible',
            Submitted_At__c = System.now().addDays(-2 - i), Stage_Entered_At__c = System.now(), Application_Key__c = key);
    }
}

// the applicant login
List<User> us = [SELECT Id, Username, IsActive, Contact.Name FROM User WHERE Username LIKE 'cb.rohan.applicant%' LIMIT 1];
if (us.isEmpty()) { System.debug('SEED|no Rohan portal user found'); }
else {
    if (!us[0].IsActive) { System.debug('SEED|Rohan user is inactive: activate it (needs a free licence)'); }
    else { System.setPassword(us[0].Id, 'Demo@Campus2026'); }
    System.debug('SEED|APPLICANT LOGIN  username: ' + us[0].Username + '   password: Demo@Campus2026   (' + us[0].Contact.Name + ')');
}
System.debug('SEED|DONE seed4. Portal: apply to B.Sc Data Science 2027, merit between 50 and 100.');
