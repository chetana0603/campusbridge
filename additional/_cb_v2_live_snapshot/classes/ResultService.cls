/**
 * ResultService - from "exam held" to published grades and GPA.
 * 1. openMarking(): one blank result sheet per booked student; the sitting becomes Completed; the students' semesters become Results Pending.
 * 2. publish(): checks every sheet has valid marks (or the student is a No Show), then fixes grade, outcome and grade points in one go.
 *    Rule: total = coursework (max 40) + exam scaled to 60; pass needs total >= 40 AND at least 40% of the exam paper.
 *    Grades: S 90+ (10), A 80+ (9), B 70+ (8), C 60+ (7), D 50+ (6), E 40+ (5), F below / failed (0).
 * 3. When every course of a semester is published, SGPA is saved and the semester becomes Results Published; CGPA is refreshed.
 * 4. Everything is repeat-safe: opening or publishing twice does nothing the second time.
 * 5. A bad row (missing or out-of-range marks) stops the whole publish, so results are never half-released.
 */
public with sharing class ResultService {

    public class ResultException extends Exception {}

    public static final Decimal COURSEWORK_MAX = 40;
    public static final Decimal EXAM_WEIGHT = 60;
    public static final Decimal PASS_TOTAL = 40;
    public static final Decimal PASS_EXAM_PERCENT = 40;

    // ---------------------------------------------------------------- step 1
    public static String openMarking(Id sittingId) {
        List<Exam_Sitting__c> locked = [SELECT Id FROM Exam_Sitting__c WHERE Id = :sittingId FOR UPDATE];
        if (locked.isEmpty()) { throw new ResultException('Exam sitting not found.'); }
        Exam_Sitting__c sit = [SELECT Id, Status__c, Course__r.Name FROM Exam_Sitting__c WHERE Id = :sittingId];
        if (sit.Status__c == 'Draft' || sit.Status__c == 'Cancelled') {
            throw new ResultException('This exam is ' + sit.Status__c + ', so marking cannot be opened.');
        }
        List<Exam_Registration__c> ers = [
            SELECT Id, Status__c, Registration__r.Semester_Enrollment__c FROM Exam_Registration__c
            WHERE Sitting__c = :sittingId AND Status__c IN ('Registered', 'Sat', 'No Show')];
        Set<Id> have = new Set<Id>();
        for (Result_Attempt__c r : [SELECT Exam_Registration__c FROM Result_Attempt__c WHERE Exam_Registration__c IN :ers]) { have.add(r.Exam_Registration__c); }

        List<Result_Attempt__c> sheets = new List<Result_Attempt__c>();
        List<Exam_Registration__c> toSat = new List<Exam_Registration__c>();
        Set<Id> seIds = new Set<Id>();
        for (Exam_Registration__c er : ers) {
            if (!have.contains(er.Id)) {
                sheets.add(new Result_Attempt__c(Exam_Registration__c = er.Id, Status__c = 'Draft', Revision_No__c = 1, Revision_Key__c = er.Id + '|1'));
            }
            if (er.Status__c == 'Registered') { toSat.add(new Exam_Registration__c(Id = er.Id, Status__c = 'Sat')); }
            seIds.add(er.Registration__r.Semester_Enrollment__c);
        }
        insert sheets;
        update toSat;
        List<Semester_Enrollment__c> ses = [SELECT Id FROM Semester_Enrollment__c WHERE Id IN :seIds AND Status__c = 'Registered'];
        for (Semester_Enrollment__c se : ses) { se.Status__c = 'Results Pending'; }
        update ses;
        if (sit.Status__c != 'Completed') { update new Exam_Sitting__c(Id = sittingId, Status__c = 'Completed'); }
        if (sheets.isEmpty()) { return 'Marking was already open for ' + sit.Course__r.Name + '.'; }
        return 'Marking opened for ' + sit.Course__r.Name + ': ' + sheets.size() + ' result sheets created. Enter the marks in the Result Attempts list, then publish.';
    }

    // ---------------------------------------------------------------- step 2
    public static String publish(Id sittingId) {
        List<Exam_Sitting__c> locked = [SELECT Id FROM Exam_Sitting__c WHERE Id = :sittingId FOR UPDATE];
        if (locked.isEmpty()) { throw new ResultException('Exam sitting not found.'); }
        Exam_Sitting__c sit = [SELECT Id, Raw_Max__c, Course__r.Name FROM Exam_Sitting__c WHERE Id = :sittingId];
        Decimal rawMax = (sit.Raw_Max__c == null || sit.Raw_Max__c <= 0) ? 100 : sit.Raw_Max__c;

        List<Result_Attempt__c> drafts = [
            SELECT Id, Coursework_Points__c, Exam_Raw_Score__c, Exam_Registration__r.Status__c, Exam_Registration__r.Registration__c
            FROM Result_Attempt__c WHERE Exam_Registration__r.Sitting__c = :sittingId AND Status__c = 'Draft'];
        if (drafts.isEmpty()) { return 'Nothing to publish for ' + sit.Course__r.Name + ': no draft results (open marking first, or they are already published).'; }

        Integer missing = 0;
        Integer outOfRange = 0;
        for (Result_Attempt__c r : drafts) {
            if (r.Exam_Registration__r.Status__c == 'No Show') { continue; }
            if (r.Coursework_Points__c == null || r.Exam_Raw_Score__c == null) { missing++; continue; }
            if (r.Coursework_Points__c < 0 || r.Coursework_Points__c > COURSEWORK_MAX || r.Exam_Raw_Score__c < 0 || r.Exam_Raw_Score__c > rawMax) { outOfRange++; }
        }
        if (missing > 0) {
            throw new ResultException(missing + ' result(s) still have no marks. Enter coursework and exam marks for every student (or mark absent students as No Show on their exam booking), then publish again.');
        }
        if (outOfRange > 0) {
            throw new ResultException(outOfRange + ' result(s) have marks out of range. Coursework must be 0 to ' + COURSEWORK_MAX + ' and the exam score 0 to ' + rawMax + '.');
        }

        Datetime now = System.now();
        List<Course_Registration__c> regs = new List<Course_Registration__c>();
        Set<Id> regIds = new Set<Id>();
        Integer passed = 0;
        for (Result_Attempt__c r : drafts) {
            if (r.Exam_Registration__r.Status__c == 'No Show') {
                r.Total_Percent__c = 0; r.Outcome__c = 'No Show'; r.Grade_Code__c = 'F'; r.Grade_Points__c = 0;
            } else {
                Decimal examPercent = r.Exam_Raw_Score__c / rawMax * 100;
                Decimal total = (r.Coursework_Points__c + r.Exam_Raw_Score__c / rawMax * EXAM_WEIGHT).setScale(2, RoundingMode.HALF_UP);
                Boolean pass = total >= PASS_TOTAL && examPercent >= PASS_EXAM_PERCENT;
                r.Total_Percent__c = total;
                r.Outcome__c = pass ? 'Pass' : 'Fail';
                r.Grade_Code__c = pass ? gradeFor(total) : 'F';
                r.Grade_Points__c = pass ? pointsFor(total) : 0;
                if (pass) { passed++; }
            }
            r.Status__c = 'Published';
            r.Published_At__c = now;
            r.Published_By__c = UserInfo.getUserId();
            Id regId = r.Exam_Registration__r.Registration__c;
            regs.add(new Course_Registration__c(Id = regId, Current_Result__c = r.Id, Status__c = 'Completed', Open_Key__c = null));
            regIds.add(regId);
        }
        update drafts;
        update regs;

        Set<Id> seIds = new Set<Id>();
        for (Course_Registration__c c : [SELECT Semester_Enrollment__c FROM Course_Registration__c WHERE Id IN :regIds]) { seIds.add(c.Semester_Enrollment__c); }
        Integer semsDone = recalculate(seIds);
        return 'Published ' + drafts.size() + ' results for ' + sit.Course__r.Name + ' (' + passed + ' passed, ' + (drafts.size() - passed) + ' not). '
            + semsDone + ' semester(s) are now complete with SGPA and CGPA updated.';
    }

    // ---------------------------------------------------------------- grades
    public static String gradeFor(Decimal total) {
        if (total >= 90) { return 'S'; }
        if (total >= 80) { return 'A'; }
        if (total >= 70) { return 'B'; }
        if (total >= 60) { return 'C'; }
        if (total >= 50) { return 'D'; }
        if (total >= 40) { return 'E'; }
        return 'F';
    }

    public static Decimal pointsFor(Decimal total) {
        if (total >= 90) { return 10; }
        if (total >= 80) { return 9; }
        if (total >= 70) { return 8; }
        if (total >= 60) { return 7; }
        if (total >= 50) { return 6; }
        if (total >= 40) { return 5; }
        return 0;
    }

    // ---------------------------------------------------------------- GPA
    /** Returns how many semesters became complete. SGPA = sum(credits x points) / sum(credits) for the semester. */
    @TestVisible
    private static Integer recalculate(Set<Id> seIds) {
        List<Semester_Enrollment__c> ses = [
            SELECT Id, Semester_No__c, Program_Enrollment__c, Program_Enrollment__r.Student__c,
                   Program_Enrollment__r.Student__r.Email, Program_Enrollment__r.Student__r.FirstName
            FROM Semester_Enrollment__c WHERE Id IN :seIds];
        Map<Id, List<Course_Registration__c>> bySe = new Map<Id, List<Course_Registration__c>>();
        for (Course_Registration__c r : [
                SELECT Credits__c, Semester_Enrollment__c,
                        Current_Result__c,
                        Current_Result__r.Status__c,
                        Current_Result__r.Grade_Points__c
                FROM Course_Registration__c WHERE Semester_Enrollment__c IN :seIds AND Status__c IN ('Confirmed', 'Completed')]) {
            if (!bySe.containsKey(r.Semester_Enrollment__c)) { bySe.put(r.Semester_Enrollment__c, new List<Course_Registration__c>()); }
            bySe.get(r.Semester_Enrollment__c).add(r);
        }
        List<Semester_Enrollment__c> done = new List<Semester_Enrollment__c>();
        Set<Id> peIds = new Set<Id>();
        for (Semester_Enrollment__c se : ses) {
            List<Course_Registration__c> rs = bySe.get(se.Id);
            if (rs == null || rs.isEmpty()) { continue; }
            Boolean allPublished = true;
            Decimal weighted = 0;
            Decimal credits = 0;
            for (Course_Registration__c r : rs) {
                if (r.Current_Result__c == null || r.Current_Result__r.Status__c != 'Published') { allPublished = false; break; }
                weighted += r.Credits__c * r.Current_Result__r.Grade_Points__c;
                credits += r.Credits__c;
            }
            if (!allPublished || credits == 0) { continue; }
            se.SGPA__c = (weighted / credits).setScale(2, RoundingMode.HALF_UP);
            se.Status__c = 'Results Published';
            done.add(se);
            peIds.add(se.Program_Enrollment__c);
        }
        if (done.isEmpty()) { return 0; }
        update done;
        updateCgpa(peIds);
        for (Semester_Enrollment__c se : done) {
            Contact st = se.Program_Enrollment__r.Student__r;
            if (st.Email != null) {
                NotificationService.queueOne(new NotificationService.Request('Result', se.Program_Enrollment__r.Student__c, st.Email,
                    'Semester ' + Integer.valueOf(se.Semester_No__c) + ' results are published',
                    'Hello ' + st.FirstName + ',\n\nYour semester ' + Integer.valueOf(se.Semester_No__c) + ' results are published. SGPA: ' + se.SGPA__c
                    + '. Open the student portal to see each course grade.', 'RESULT|' + se.Id));
            }
        }
        return done.size();
    }

    /** CGPA counts each curriculum slot once, using the best grade the student has earned for it (so a cleared backlog replaces the F). */
    private static void updateCgpa(Set<Id> peIds) {
        Map<Id, Map<Id, Course_Registration__c>> best = new Map<Id, Map<Id, Course_Registration__c>>();
        for (Course_Registration__c r : [
                SELECT Credits__c, Curriculum_Item__c, Semester_Enrollment__r.Program_Enrollment__c, Current_Result__r.Grade_Points__c
                FROM Course_Registration__c
                WHERE Semester_Enrollment__r.Program_Enrollment__c IN :peIds AND Current_Result__r.Status__c = 'Published']) {
            Id pe = r.Semester_Enrollment__r.Program_Enrollment__c;
            if (!best.containsKey(pe)) { best.put(pe, new Map<Id, Course_Registration__c>()); }
            Course_Registration__c cur = best.get(pe).get(r.Curriculum_Item__c);
            if (cur == null || r.Current_Result__r.Grade_Points__c > cur.Current_Result__r.Grade_Points__c) { best.get(pe).put(r.Curriculum_Item__c, r); }
        }
        List<Program_Enrollment__c> upd = new List<Program_Enrollment__c>();
        for (Id pe : best.keySet()) {
            Decimal weighted = 0;
            Decimal credits = 0;
            for (Course_Registration__c r : best.get(pe).values()) {
                weighted += r.Credits__c * r.Current_Result__r.Grade_Points__c;
                credits += r.Credits__c;
            }
            if (credits > 0) { upd.add(new Program_Enrollment__c(Id = pe, CGPA__c = (weighted / credits).setScale(2, RoundingMode.HALF_UP))); }
        }
        update upd;
    }
}