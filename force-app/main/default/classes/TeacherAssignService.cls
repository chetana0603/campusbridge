/**
 * TeacherAssignService - the HOD gives a teacher to a course section.
 * 1. Only the HOD of the course's department (or the Registrar) can assign.
 * 2. The person assigned must be an active user with the Faculty role.
 * 3. Only that teacher can then take attendance for the section (SlotAttendanceService checks this).
 * 4. Assigning the same teacher again changes nothing; assigning a different one replaces the first.
 */
public with sharing class TeacherAssignService {

    public static String assign(Id offeringId, Id teacherId) {
        if (offeringId == null || teacherId == null) { throw new AttendanceService.AttendanceException('Please choose the section and the teacher.'); }
        List<Course_Offering__c> offs = [SELECT Id, Instructor__c, Section_Code__c, Course__r.Name, Course__r.Department__c FROM Course_Offering__c WHERE Id = :offeringId FOR UPDATE];
        if (offs.isEmpty()) { throw new AttendanceService.AttendanceException('Course section not found.'); }
        Course_Offering__c off = offs[0];
        if (!isHodOfDepartment(off.Course__r.Department__c) && !isRegistrar()) {
            throw new AttendanceService.AttendanceException('Only the HOD of this course\'s department can assign its teachers.');
        }
        List<User> us = [SELECT Id, Name FROM User WHERE Id = :teacherId AND IsActive = true];
        if (us.isEmpty()) { throw new AttendanceService.AttendanceException('That user is not active.'); }
        Integer fac = [SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :teacherId AND PermissionSet.Name = 'CB_Faculty'];
        if (fac == 0) { throw new AttendanceService.AttendanceException(us[0].Name + ' does not have the Faculty role, so cannot be a teacher.'); }
        String what = off.Course__r.Name + ' ' + off.Section_Code__c;
        if (off.Instructor__c == teacherId) { return us[0].Name + ' is already the teacher of ' + what + '.'; }
        update new Course_Offering__c(Id = off.Id, Instructor__c = teacherId);
        return us[0].Name + ' is now the teacher of ' + what + '.' + (off.Instructor__c == null ? '' : ' The previous teacher was replaced.');
    }

    private static Boolean isHodOfDepartment(Id deptId) {
        if (deptId == null) { return false; }
        Id me = UserInfo.getUserId();
        Date today = Date.today();
        return [SELECT COUNT() FROM Staff_Assignment__c WHERE Staff__c = :me AND Role__c = 'HOD' AND Department__c = :deptId
                AND Starts_On__c <= :today AND (Ends_On__c = null OR Ends_On__c >= :today)] > 0;
    }

    private static Boolean isRegistrar() {
        Id me = UserInfo.getUserId();
        try { return [SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :me AND PermissionSet.Name = 'CB_Registrar'] > 0; }
        catch (Exception e) { return false; }
    }
}