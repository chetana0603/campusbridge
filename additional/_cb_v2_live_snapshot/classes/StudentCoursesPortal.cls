/**
 * StudentCoursesPortal - the "My courses and results" table on the portal.
 * 1. Finds the Contact of the signed-in portal user (never anyone else's).
 * 2. Lists that person's course registrations with the published result for each, semester by semester.
 * 3. A result is shown only once it is Published; before that the row says it is pending.
 */
public without sharing class StudentCoursesPortal {

    public class Line {
        @AuraEnabled public Integer semester;
        @AuraEnabled public String course;
        @AuraEnabled public Decimal credits;
        @AuraEnabled public String status;
        @AuraEnabled public String outcome;
        @AuraEnabled public String grade;
        @AuraEnabled public Decimal points;
        @AuraEnabled public Boolean published = false;
    }

    @AuraEnabled(cacheable=true)
    public static List<Line> getMine() {
        List<User> me = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        if (me.isEmpty() || me[0].ContactId == null) { throw new AuraHandledException('This page shows a student\'s own courses. Please sign in as a student.'); }
        return forContact(me[0].ContactId);
    }

    public static List<Line> forContact(Id contactId) {
        List<Course_Registration__c> rows = [
            SELECT Id, Credits__c, Status__c, Semester_Enrollment__r.Semester_No__c, Curriculum_Item__r.Course__r.Name,
                   Current_Result__r.Outcome__c, Current_Result__r.Grade_Code__c, Current_Result__r.Grade_Points__c, Current_Result__r.Status__c
            FROM Course_Registration__c
            WHERE Semester_Enrollment__r.Program_Enrollment__r.Student__c = :contactId
            ORDER BY Semester_Enrollment__r.Semester_No__c, Curriculum_Item__r.Course__r.Name
            LIMIT 200];
        List<Line> out = new List<Line>();
        for (Integer i = 0; i < rows.size(); i++) {
            Course_Registration__c r = rows[i];
            Line l = new Line();
            l.semester = r.Semester_Enrollment__r == null || r.Semester_Enrollment__r.Semester_No__c == null ? null : Integer.valueOf(r.Semester_Enrollment__r.Semester_No__c);
            l.course = r.Curriculum_Item__r == null || r.Curriculum_Item__r.Course__r == null ? '' : r.Curriculum_Item__r.Course__r.Name;
            l.credits = r.Credits__c;
            l.status = r.Status__c;
            if (r.Current_Result__r != null && r.Current_Result__r.Status__c == 'Published') {
                l.published = true;
                l.outcome = r.Current_Result__r.Outcome__c;
                l.grade = r.Current_Result__r.Grade_Code__c;
                l.points = r.Current_Result__r.Grade_Points__c;
            }
            out.add(l);
        }
        return out;
    }
}