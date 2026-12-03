/** TeacherAssignServiceTest - the HOD assigns a Faculty teacher; nobody else can. */
@IsTest
private class TeacherAssignServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Tch Campus', Code__c = 'TC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Tch Dept', Code__c = 'TD', Active__c = true, Course_Code_Prefix__c = 'TT');
        insert dept;
        Course__c course = new Course__c(Name = 'Tch Maths', Department__c = dept.Id, Active__c = true, Code__c = 'TM101', Scheme_Year__c = 2026, Code_Credit_Digit__c = 4, Subject_Key__c = 'TCH-A');
        insert course;
        Academic_Term__c term = new Academic_Term__c(Name = 'Tch Term', Academic_Year__c = '2026-27', Code__c = 'TT1',
            Start_date__c = Date.newInstance(2026, 8, 1), End_date__c = Date.newInstance(2026, 12, 15), Term_In_Year__c = '1');
        insert term;
        insert new Course_Offering__c(Campus__c = campus.Id, Capacity__c = 5, Course__c = course.Id, Section_Code__c = 'A', Term__c = term.Id, Status__c = 'Published', Offering_Key__c = 'TCH|A');
    }

    private static Id offering() { return [SELECT Id FROM Course_Offering__c].Id; }
    private static Id me() { return UserInfo.getUserId(); }

    /** Makes the running user a HOD of the course's department, and a Faculty member (so they can also be the teacher). */
    private static void makeMeHodAndFaculty() {
        insert new Staff_Assignment__c(Staff__c = me(), Role__c = 'HOD', Department__c = [SELECT Id FROM Department__c].Id, Starts_On__c = Date.today().addDays(-30));
        PermissionSet fac = [SELECT Id FROM PermissionSet WHERE Name = 'CB_Faculty'];
        System.runAs(new User(Id = me())) { insert new PermissionSetAssignment(AssigneeId = me(), PermissionSetId = fac.Id); }
    }

    @IsTest
    static void aNonHodCannotAssign() {
        Boolean refused = false;
        try { TeacherAssignService.assign(offering(), me()); } catch (AttendanceService.AttendanceException e) { refused = e.getMessage().contains('Only the HOD'); }
        System.assert(refused);
    }

    @IsTest
    static void theHodCanAssignAFacultyUserAndRepeatsChangeNothing() {
        makeMeHodAndFaculty();
        String first = TeacherAssignService.assign(offering(), me());
        System.assert(first.contains('is now the teacher'), first);
        System.assertEquals(me(), [SELECT Instructor__c FROM Course_Offering__c].Instructor__c);
        String again = TeacherAssignService.assign(offering(), me());
        System.assert(again.contains('already the teacher'), again);
    }

    @IsTest
    static void aUserWithoutTheFacultyRoleCannotBeATeacher() {
        insert new Staff_Assignment__c(Staff__c = me(), Role__c = 'HOD', Department__c = [SELECT Id FROM Department__c].Id, Starts_On__c = Date.today().addDays(-30));
        Boolean refused = false;
        try { TeacherAssignService.assign(offering(), me()); } catch (AttendanceService.AttendanceException e) { refused = e.getMessage().contains('Faculty role'); }
        System.assert(refused);
    }
}