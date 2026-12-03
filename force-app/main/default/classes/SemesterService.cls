/**
 * SemesterService - starts a semester for ONE student.
 * 1. Checks the term's registration window and the student's pending backlog (limit: 22 credits).
 * 2. Over the limit  -> the Semester Enrollment is saved as 'Blocked' and the student is emailed.
 * 3. Within limit    -> registers every Core course of the next semester in a published offering with a free seat.
 * 4. Safe to run twice: a semester already started for the same term is left alone.
 * 5. All checks happen before any save, so a failure never leaves half-registered students.
 */
public with sharing class SemesterService {

    public class SemesterException extends Exception {}

    public static final Decimal BACKLOG_LIMIT = 22;

    public static String start(Id peId, Id termId) {
        List<Program_Enrollment__c> locked = [SELECT Id FROM Program_Enrollment__c WHERE Id = :peId FOR UPDATE];
        if (locked.isEmpty()) { throw new SemesterException('Program enrollment not found.'); }
        Program_Enrollment__c pe = [
            SELECT Id, Status__c, Student__c, Student__r.Email, Student__r.FirstName, Class_Section__c, Roll_No__c,
                   Intake__r.Campus__c, Intake__r.Curriculum__c, Intake__r.Curriculum__r.Program__r.Duration_Semester__c
            FROM Program_Enrollment__c WHERE Id = :peId];
        if (pe.Status__c != 'Active') {
            throw new SemesterException('Only Active students can start a semester. Current status: ' + pe.Status__c + '.');
        }

        List<Academic_Term__c> terms = [SELECT Id, Name, Start_date__c, Registration_Open__c, Registration_Close__c FROM Academic_Term__c WHERE Id = :termId];
        if (terms.isEmpty()) { throw new SemesterException('Academic term not found.'); }
        Academic_Term__c term = terms[0];
        Datetime now = System.now();
        if (term.Registration_Open__c != null && now < term.Registration_Open__c) {
            throw new SemesterException('Registration for ' + term.Name + ' has not opened yet (opens ' + term.Registration_Open__c.format() + ').');
        }
        if (term.Registration_Close__c != null && now > term.Registration_Close__c) {
            throw new SemesterException('Registration for ' + term.Name + ' closed on ' + term.Registration_Close__c.format() + '.');
        }

        // Which semester is next? A Blocked semester is re-checked instead of skipped.
        List<Semester_Enrollment__c> existing = [
            SELECT Id, Semester_No__c, Status__c, Term__c FROM Semester_Enrollment__c
            WHERE Program_Enrollment__c = :peId ORDER BY Semester_No__c DESC LIMIT 1];
        Semester_Enrollment__c se = null;
        Integer semNo = 1;
        if (!existing.isEmpty()) {
            Semester_Enrollment__c top = existing[0];
            if (top.Status__c == 'Blocked') {
                se = top;
                semNo = Integer.valueOf(top.Semester_No__c);
            } else if (top.Term__c == termId) {
                return 'Already started: semester ' + Integer.valueOf(top.Semester_No__c) + ' is already registered for ' + term.Name + '.';
            } else {
                semNo = Integer.valueOf(top.Semester_No__c) + 1;
            }
        }
        Decimal duration = pe.Intake__r.Curriculum__r.Program__r.Duration_Semester__c;
        if (duration != null && semNo > duration) {
            throw new SemesterException('This student has completed all ' + Integer.valueOf(duration) + ' semesters of the programme.');
        }

        if (se == null) {
            se = new Semester_Enrollment__c(Program_Enrollment__c = peId, Semester_No__c = semNo, Enrollment_Key__c = peId + '|' + semNo);
        }
        se.Term__c = termId;

        // The 22-credit backlog gate
        Decimal backlog = backlogCredits(peId);
        if (backlog > BACKLOG_LIMIT) {
            se.Status__c = 'Blocked';
            upsert se;
            tell(pe, 'Semester ' + semNo + ' registration is on hold',
                'You have ' + backlog + ' credits of pending backlog, above the allowed ' + BACKLOG_LIMIT
                + '. Please clear your backlog courses through the supplementary exams or contact the academic office.', 'SEMBLOCK|' + se.Id);
            return 'Blocked: backlog of ' + backlog + ' credits is above the limit of ' + BACKLOG_LIMIT + '.';
        }

        // Core courses of this semester
        List<Curriculum_Item__c> items = [
            SELECT Id, Course__c, Course__r.Name, Credits__c FROM Curriculum_Item__c
            WHERE Curriculum__c = :pe.Intake__r.Curriculum__c AND Semester_No__c = :semNo
              AND Slot_Type__c = 'Core' AND Course__c != null ORDER BY Slot_Code__c];
        if (items.isEmpty()) {
            throw new SemesterException('The curriculum has no Core courses for semester ' + semNo + '. Add Curriculum Items first.');
        }
        Set<Id> courseIds = new Set<Id>();
        for (Curriculum_Item__c i : items) { courseIds.add(i.Course__c); }

        // Published offerings with seats left (locked so two students cannot take the last seat)
        List<Course_Offering__c> offerings = [
            SELECT Id, Course__c, Section_Code__c, Capacity__c FROM Course_Offering__c
            WHERE Term__c = :termId AND Status__c = 'Published' AND Campus__c = :pe.Intake__r.Campus__c AND Course__c IN :courseIds
            FOR UPDATE];
        Map<Id, Decimal> taken = new Map<Id, Decimal>();
        for (AggregateResult ar : [SELECT Offering__c o, COUNT(Id) n FROM Course_Registration__c
                                   WHERE Offering__c IN :offerings AND Status__c = 'Confirmed' GROUP BY Offering__c]) {
            taken.put((Id) ar.get('o'), (Decimal) ar.get('n'));
        }
        Map<Id, Course_Offering__c> chosen = new Map<Id, Course_Offering__c>();   // course -> offering
        List<String> problems = new List<String>();
        for (Curriculum_Item__c i : items) {
            Course_Offering__c pick = null;
            for (Course_Offering__c o : offerings) {
                Boolean hasSeat = (taken.containsKey(o.Id) ? taken.get(o.Id) : 0) < o.Capacity__c;
                // among sections with a free seat, prefer the student's own class section; otherwise the lowest section code (A before B)
                if (o.Course__c == i.Course__c && hasSeat) {
                    Boolean mine = pe.Class_Section__c != null && o.Section_Code__c == pe.Class_Section__c;
                    Boolean pickIsMine = pick != null && pe.Class_Section__c != null && pick.Section_Code__c == pe.Class_Section__c;
                    if (pick == null || (mine && !pickIsMine) || (mine == pickIsMine && o.Section_Code__c < pick.Section_Code__c)) { pick = o; }
                }
            }
            if (pick == null) { problems.add(i.Course__r.Name); } else { chosen.put(i.Course__c, pick); }
        }
        if (!problems.isEmpty()) {
            throw new SemesterException('No published offering with a free seat in ' + term.Name + ' for: ' + String.join(problems, ', ') + '.');
        }

        // Everything checked - now save
        se.Status__c = 'Registered';
        se.Section_Code__c = pe.Class_Section__c != null ? pe.Class_Section__c : chosen.get(items[0].Course__c).Section_Code__c;
        se.Roll_No__c = pe.Roll_No__c;
        upsert se;
        List<Course_Registration__c> regs = new List<Course_Registration__c>();
        for (Curriculum_Item__c i : items) {
            regs.add(new Course_Registration__c(
                Semester_Enrollment__c = se.Id, Curriculum_Item__c = i.Id, Offering__c = chosen.get(i.Course__c).Id,
                Credits__c = i.Credits__c, Status__c = 'Confirmed', Open_Key__c = peId + '|' + i.Id));
        }
        insert regs;
        FinanceService.createSemesterCharge(se.Id, pe.Student__c, pe.Intake__r.Curriculum__c, semNo, term.Start_date__c);   // tuition bill (skipped if no fee schedule)
        tell(pe, 'Semester ' + semNo + ' registration confirmed',
            'You are registered for ' + regs.size() + ' courses in ' + term.Name + '. Check your timetable and exam dates in the portal.', 'SEMSTART|' + se.Id);
        return 'Registered ' + regs.size() + ' courses for semester ' + semNo + ' (' + term.Name + ').';
    }

    /** Credits of courses the student has failed and not yet passed on a later attempt. */
    @TestVisible
    private static Decimal backlogCredits(Id peId) {
        Set<Id> cleared = new Set<Id>();
        Map<Id, Decimal> failed = new Map<Id, Decimal>();
        for (Course_Registration__c r : [
                SELECT Curriculum_Item__c, Credits__c, Current_Result__r.Outcome__c FROM Course_Registration__c
                WHERE Semester_Enrollment__r.Program_Enrollment__c = :peId
                  AND Current_Result__c != null AND Current_Result__r.Status__c = 'Published']) {
            if (r.Current_Result__r.Outcome__c == 'Pass') { cleared.add(r.Curriculum_Item__c); }
            else { failed.put(r.Curriculum_Item__c, r.Credits__c); }
        }
        Decimal total = 0;
        for (Id item : failed.keySet()) { if (!cleared.contains(item)) { total += failed.get(item); } }
        return total;
    }

    private static void tell(Program_Enrollment__c pe, String subject, String body, String key) {
        if (pe.Student__r.Email == null) { return; }
        NotificationService.queueOne(new NotificationService.Request('Semester', pe.Student__c, pe.Student__r.Email,
            subject, 'Hello ' + pe.Student__r.FirstName + ',\n\n' + body, key));
    }
}