/**
 * StudentSummaryService - one read-only picture of a student, used by the summary card (LWC) and the REST endpoint.
 * 1. Identity and enrolment: name, PRN, SRN, intake, status, CGPA, latest semester and SGPA.
 * 2. Money: unpaid and part-paid charges with the balance on each, and the total due.
 * 3. Attendance: the lowest percentage across this semester's courses, with a warning below the 75% rule.
 * 4. Upcoming exams with hall tickets, courses not yet passed, current scholarship, events joined and open cases.
 * 5. It only reads data, so it can never change a record, and a student with no enrolment still gets a valid (shorter) summary.
 */
public inherited sharing class StudentSummaryService {

    public class ExamLine {
        @AuraEnabled public String course;
        @AuraEnabled public String ticket;
        @AuraEnabled public Datetime startsAt;
    }
    public class ChargeLine {
        @AuraEnabled public Id chargeId;
        @AuraEnabled public String category;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public Decimal balance;
        @AuraEnabled public String status;
    }
    public class Summary {
        @AuraEnabled public Id contactId;
        @AuraEnabled public String name;
        @AuraEnabled public String prn;
        @AuraEnabled public String srn;
        @AuraEnabled public String intake;
        @AuraEnabled public String enrollmentStatus;
        @AuraEnabled public Integer currentSemester;
        @AuraEnabled public String semesterStatus;
        @AuraEnabled public Decimal cgpa;
        @AuraEnabled public Decimal sgpa;
        @AuraEnabled public Decimal feesDue = 0;
        @AuraEnabled public Decimal lowestAttendance;
        @AuraEnabled public Boolean attendanceWarning = false;
        @AuraEnabled public Decimal scholarshipRate;
        @AuraEnabled public Integer notPassedCourses = 0;
        @AuraEnabled public Integer eventsRegistered = 0;
        @AuraEnabled public Integer openCases = 0;
        @AuraEnabled public List<ExamLine> exams = new List<ExamLine>();
        @AuraEnabled public List<ChargeLine> charges = new List<ChargeLine>();
    }

    public static Summary forContact(Id contactId) {
        List<Contact> cs = [SELECT Id, FirstName, LastName, Personal_registration_no__c FROM Contact WHERE Id = :contactId];
        if (cs.isEmpty()) { return null; }
        Contact c = cs[0];
        Summary s = new Summary();
        s.contactId = c.Id;
        s.name = (String.isBlank(c.FirstName) ? '' : c.FirstName + ' ') + c.LastName;
        s.prn = c.Personal_registration_no__c;

        List<Program_Enrollment__c> pes = [SELECT Id, SRN__c, CGPA__c, Status__c, Intake__r.Intake_Code__c FROM Program_Enrollment__c
                                           WHERE Student__c = :c.Id ORDER BY Starts_On__c DESC LIMIT 1];
        if (!pes.isEmpty()) {
            Program_Enrollment__c pe = pes[0];
            s.srn = pe.SRN__c;
            s.intake = pe.Intake__r.Intake_Code__c;
            s.enrollmentStatus = pe.Status__c;
            s.cgpa = pe.CGPA__c;
            List<Semester_Enrollment__c> ses = [SELECT Semester_No__c, SGPA__c, Status__c FROM Semester_Enrollment__c
                                                WHERE Program_Enrollment__c = :pe.Id ORDER BY Semester_No__c DESC LIMIT 1];
            if (!ses.isEmpty()) {
                s.currentSemester = Integer.valueOf(ses[0].Semester_No__c);
                s.sgpa = ses[0].SGPA__c;
                s.semesterStatus = ses[0].Status__c;
            }
            s.notPassedCourses = [SELECT COUNT() FROM Course_Registration__c WHERE Semester_Enrollment__r.Program_Enrollment__c = :pe.Id
                                  AND Status__c = 'Completed' AND Current_Result__r.Outcome__c != 'Pass'];
            attendance(s, pe.Id);
            for (Scholarship_Award__c a : [SELECT Rate_Percent__c FROM Scholarship_Award__c WHERE Semester_Enrollment__r.Program_Enrollment__c = :pe.Id
                                           AND Status__c IN ('Finalized', 'Applied') ORDER BY CreatedDate DESC LIMIT 1]) {
                s.scholarshipRate = a.Rate_Percent__c;
            }
        }
        charges(s, c.Id);
        for (Exam_Registration__c e : [SELECT Ticket_Number__c, Sitting__r.Starts_At__c, Sitting__r.Course__r.Name FROM Exam_Registration__c
                                       WHERE Registration__r.Semester_Enrollment__r.Program_Enrollment__r.Student__c = :c.Id
                                         AND Status__c = 'Registered' AND Sitting__r.Starts_At__c > :System.now()
                                       ORDER BY Sitting__r.Starts_At__c LIMIT 5]) {
            ExamLine l = new ExamLine();
            l.course = e.Sitting__r.Course__r.Name;
            l.ticket = e.Ticket_Number__c;
            l.startsAt = e.Sitting__r.Starts_At__c;
            s.exams.add(l);
        }
        s.eventsRegistered = [SELECT COUNT() FROM Event_Registration__c WHERE Participant__c = :c.Id AND Status__c = 'Selected'];
        s.openCases = [SELECT COUNT() FROM Case WHERE ContactId = :c.Id AND Status != 'Closed'];
        return s;
    }

    private static void attendance(Summary s, Id peId) {
        Map<Id, Integer> total = new Map<Id, Integer>();
        Map<Id, Integer> attended = new Map<Id, Integer>();
        for (Attendance_Record__c r : [SELECT Registration__c, Status__c FROM Attendance_Record__c
                                       WHERE Session__r.Status__c = 'Held' AND Registration__r.Status__c = 'Confirmed'
                                         AND Registration__r.Semester_Enrollment__r.Program_Enrollment__c = :peId LIMIT 5000]) {
            total.put(r.Registration__c, (total.containsKey(r.Registration__c) ? total.get(r.Registration__c) : 0) + 1);
            if (r.Status__c == 'Present' || r.Status__c == 'Excused') {
                attended.put(r.Registration__c, (attended.containsKey(r.Registration__c) ? attended.get(r.Registration__c) : 0) + 1);
            }
        }
        for (Id regId : total.keySet()) {
            Decimal pct = (Decimal.valueOf(attended.containsKey(regId) ? attended.get(regId) : 0) * 100 / total.get(regId)).setScale(1, RoundingMode.HALF_UP);
            if (s.lowestAttendance == null || pct < s.lowestAttendance) { s.lowestAttendance = pct; }
        }
        s.attendanceWarning = s.lowestAttendance != null && s.lowestAttendance < AttendanceService.MIN_PERCENT;
    }

    private static void charges(Summary s, Id studentId) {
        Map<Id, Student_Charge__c> chs = new Map<Id, Student_Charge__c>([SELECT Id, Category__c, Due_Date__c, Gross_Amount__c, Discount_Amount__c, Status__c
                                                                         FROM Student_Charge__c WHERE Student__c = :studentId AND Status__c IN ('Open', 'Part Paid')
                                                                         ORDER BY Due_Date__c LIMIT 20]);
        Map<Id, Decimal> paid = new Map<Id, Decimal>();
        for (AggregateResult ar : [SELECT Charge__c cid, SUM(Amount__c) total FROM Payment_Allocation__c
                                   WHERE Charge__c IN :chs.keySet() AND Status__c = 'Posted' GROUP BY Charge__c]) {
            paid.put((Id) ar.get('cid'), (Decimal) ar.get('total'));
        }
        for (Student_Charge__c ch : chs.values()) {
            Decimal net = (ch.Gross_Amount__c == null ? 0 : ch.Gross_Amount__c) - (ch.Discount_Amount__c == null ? 0 : ch.Discount_Amount__c);
            Decimal balance = net - (paid.containsKey(ch.Id) && paid.get(ch.Id) != null ? paid.get(ch.Id) : 0);
            ChargeLine l = new ChargeLine();
            l.chargeId = ch.Id;
            l.category = ch.Category__c;
            l.dueDate = ch.Due_Date__c;
            l.balance = balance;
            l.status = ch.Status__c;
            s.charges.add(l);
            s.feesDue += balance;
        }
    }
}