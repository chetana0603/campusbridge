/**
 * StudentTermPortal - the "My semester" cards on the student portal.
 * 1. Finds the Contact of the signed-in portal user (never anyone else's).
 * 2. Lists the courses of the student's latest semester with section, teacher, attendance % and exam booking.
 * 3. Lists the student's fees (charges) and event registrations.
 */
public without sharing class StudentTermPortal {

    public class Course {
        @AuraEnabled public String course;
        @AuraEnabled public Decimal credits;
        @AuraEnabled public String section;
        @AuraEnabled public String teacher;
        @AuraEnabled public Integer held = 0;
        @AuraEnabled public Integer present = 0;
        @AuraEnabled public Decimal attendancePct;
        @AuraEnabled public Boolean lowAttendance = false;
        @AuraEnabled public Datetime examAt;
        @AuraEnabled public String examStatus;
    }
    public class Fee {
        @AuraEnabled public String category;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public String status;
    }
    public class Evt {
        @AuraEnabled public String name;
        @AuraEnabled public Datetime startsAt;
        @AuraEnabled public String status;
    }
    public class Term {
        @AuraEnabled public Integer semester;
        @AuraEnabled public String termStatus;
        @AuraEnabled public List<Course> courses = new List<Course>();
        @AuraEnabled public List<Fee> fees = new List<Fee>();
        @AuraEnabled public List<Evt> events = new List<Evt>();
        @AuraEnabled public Decimal amountDue = 0;
    }

    @AuraEnabled(cacheable=true)
    public static Term getMine() {
        List<User> me = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
        if (me.isEmpty() || me[0].ContactId == null) { throw new AuraHandledException('This page shows a student\'s own semester. Please sign in as a student.'); }
        return forContact(me[0].ContactId);
    }

    public static Term forContact(Id contactId) {
        Term t = new Term();
        List<Semester_Enrollment__c> ses = [SELECT Id, Semester_No__c, Status__c FROM Semester_Enrollment__c
            WHERE Program_Enrollment__r.Student__c = :contactId ORDER BY Semester_No__c DESC LIMIT 1];
        if (!ses.isEmpty()) {
            t.semester = ses[0].Semester_No__c == null ? null : Integer.valueOf(ses[0].Semester_No__c);
            t.termStatus = ses[0].Status__c;
            List<Course_Registration__c> regs = [SELECT Id, Credits__c, Curriculum_Item__r.Course__r.Name, Offering__r.Section_Code__c, Offering__r.Instructor__r.Name
                FROM Course_Registration__c WHERE Semester_Enrollment__c = :ses[0].Id ORDER BY Curriculum_Item__r.Course__r.Name LIMIT 50];
            Map<Id, Course> byReg = new Map<Id, Course>();
            for (Course_Registration__c r : regs) {
                Course c = new Course();
                c.course = r.Curriculum_Item__r == null || r.Curriculum_Item__r.Course__r == null ? '' : r.Curriculum_Item__r.Course__r.Name;
                c.credits = r.Credits__c;
                if (r.Offering__r != null) {
                    c.section = r.Offering__r.Section_Code__c;
                    c.teacher = r.Offering__r.Instructor__r == null ? null : r.Offering__r.Instructor__r.Name;
                }
                byReg.put(r.Id, c);
                t.courses.add(c);
            }
            for (Attendance_Record__c a : [SELECT Registration__c, Status__c FROM Attendance_Record__c
                    WHERE Registration__c IN :byReg.keySet() AND Session__r.Status__c = 'Held']) {
                Course c = byReg.get(a.Registration__c);
                c.held++;
                if (a.Status__c == 'Present' || a.Status__c == 'Excused') { c.present++; }
            }
            for (Course c : t.courses) {
                if (c.held > 0) {
                    c.attendancePct = (Decimal.valueOf(c.present) * 100 / c.held).setScale(0, RoundingMode.HALF_UP);
                    c.lowAttendance = c.attendancePct < AttendanceService.MIN_PERCENT;
                }
            }
            Set<Id> seen = new Set<Id>();
            for (Exam_Registration__c e : [SELECT Registration__c, Status__c, Sitting__r.Starts_At__c FROM Exam_Registration__c
                    WHERE Registration__c IN :byReg.keySet() ORDER BY Sitting__r.Starts_At__c DESC]) {
                if (seen.add(e.Registration__c)) {
                    Course c = byReg.get(e.Registration__c);
                    c.examAt = e.Sitting__r == null ? null : e.Sitting__r.Starts_At__c;
                    c.examStatus = e.Status__c;
                }
            }
        }
        for (Student_Charge__c s : [SELECT Category__c, Gross_Amount__c, Discount_Amount__c, Due_Date__c, Status__c FROM Student_Charge__c
                WHERE Student__c = :contactId ORDER BY Due_Date__c DESC NULLS LAST LIMIT 20]) {
            Fee f = new Fee();
            f.category = s.Category__c;
            f.amount = (s.Gross_Amount__c == null ? 0 : s.Gross_Amount__c) - (s.Discount_Amount__c == null ? 0 : s.Discount_Amount__c);
            f.dueDate = s.Due_Date__c;
            f.status = s.Status__c;
            t.fees.add(f);
            if (s.Status__c != 'Paid' && s.Status__c != 'Waived' && s.Status__c != 'Cancelled') { t.amountDue += f.amount; }
        }
        for (Event_Registration__c r : [SELECT Status__c, Event__r.Name, Event__r.Starts_At__c FROM Event_Registration__c
                WHERE Participant__c = :contactId ORDER BY Submitted_At__c DESC NULLS LAST LIMIT 20]) {
            Evt e = new Evt();
            e.name = r.Event__r == null ? '' : r.Event__r.Name;
            e.startsAt = r.Event__r == null ? null : r.Event__r.Starts_At__c;
            e.status = r.Status__c;
            t.events.add(e);
        }
        return t;
    }
}
