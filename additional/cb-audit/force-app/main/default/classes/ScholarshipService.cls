/**
 * ScholarshipService - merit scholarship for one semester of one intake.
 * 1. run(): ranks the students whose semester results are published by SGPA (ties: more quality points, then a fixed order).
 * 2. The top tier (policy: 10% of the class, at least 1) gets the Tier One rate (60%); the next tier of the same size gets Tier Two (40%).
 * 3. Anyone who failed a course in that semester is skipped; the rate is a discount on the NEXT semester's tuition charge.
 * 4. If the next semester's charge already exists it is discounted now; otherwise it is discounted automatically when it is created.
 * 5. Running again with the same results changes nothing; if results changed, a new revision replaces the old awards (already-applied ones stay).
 */
public with sharing class ScholarshipService {

    public class ScholarshipException extends Exception {}

    public class Cand implements Comparable {
        public Semester_Enrollment__c se;
        public Decimal qp = 0;
        public Decimal credits = 0;
        public Boolean clean = true;
        public Integer compareTo(Object o) {
            Cand c = (Cand) o;
            if (se.SGPA__c != c.se.SGPA__c) { return se.SGPA__c > c.se.SGPA__c ? -1 : 1; }
            if (qp != c.qp) { return qp > c.qp ? -1 : 1; }
            return String.valueOf(se.Id).compareTo(String.valueOf(c.se.Id));
        }
    }

    public static String run(Id intakeId, Id termId, Integer semesterNo) {
        if (intakeId == null || termId == null || semesterNo == null) { throw new ScholarshipException('Choose the intake, the term and the semester number.'); }
        List<Program_Intake__c> lock = [SELECT Id FROM Program_Intake__c WHERE Id = :intakeId FOR UPDATE];
        if (lock.isEmpty()) { throw new ScholarshipException('Intake not found.'); }
        Campus_Policy__mdt pol = Campus_Policy__mdt.getInstance('UG_Default_2026');
        Decimal tierPct = pol.Scholarship_Tier_Percent__c;
        Decimal rate1 = pol.Tier_One_Rate__c;
        Decimal rate2 = pol.Tier_Two_Rate__c;

        List<Semester_Enrollment__c> ses = [
            SELECT Id, SGPA__c, Program_Enrollment__c, Program_Enrollment__r.Student__c, Program_Enrollment__r.Student__r.Email,
                   Program_Enrollment__r.Student__r.FirstName
            FROM Semester_Enrollment__c
            WHERE Program_Enrollment__r.Intake__c = :intakeId AND Semester_No__c = :semesterNo AND Term__c = :termId
              AND Status__c = 'Results Published' AND SGPA__c != null];
        if (ses.isEmpty()) { throw new ScholarshipException('No published semester results found for this intake, term and semester.'); }

        Map<Id, Cand> byId = new Map<Id, Cand>();
        List<Cand> cands = new List<Cand>();
        for (Semester_Enrollment__c se : ses) { Cand c = new Cand(); c.se = se; byId.put(se.Id, c); cands.add(c); }
        for (Course_Registration__c r : [
                SELECT Semester_Enrollment__c, Credits__c, Current_Result__r.Grade_Points__c, Current_Result__r.Outcome__c
                FROM Course_Registration__c WHERE Semester_Enrollment__c IN :byId.keySet() AND Status__c IN ('Confirmed', 'Completed')]) {
            Cand c = byId.get(r.Semester_Enrollment__c);
            if (r.Current_Result__r.Outcome__c != 'Pass') { c.clean = false; }
            if (r.Credits__c != null && r.Current_Result__r.Grade_Points__c != null) {
                c.credits += r.Credits__c;
                c.qp += r.Credits__c * r.Current_Result__r.Grade_Points__c;
            }
        }
        cands.sort();

        List<String> parts = new List<String>();
        for (Cand c : cands) { parts.add(c.se.Id + ':' + c.se.SGPA__c + ':' + c.qp + ':' + c.clean); }
        String fingerprint = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(String.join(parts, ';'))));

        String runKey = 'SCH|' + intakeId + '|' + termId + '|' + semesterNo;
        List<Scholarship_Run__c> old = [SELECT Id, Revision_No__c, Input_Fingerprint__c FROM Scholarship_Run__c WHERE Run_Key__c = :runKey];
        Integer revision = 1;
        String note = '';
        if (!old.isEmpty()) {
            if (old[0].Input_Fingerprint__c == fingerprint) { return 'Scholarships are already up to date (revision ' + Integer.valueOf(old[0].Revision_No__c) + ').'; }
            revision = Integer.valueOf(old[0].Revision_No__c == null ? 1 : old[0].Revision_No__c) + 1;
            update new Scholarship_Run__c(Id = old[0].Id, Status__c = 'Superseded', Run_Key__c = null);
            List<Scholarship_Award__c> olds = [SELECT Id, Status__c FROM Scholarship_Award__c WHERE Run__c = :old[0].Id];
            List<Scholarship_Award__c> sup = new List<Scholarship_Award__c>();
            for (Scholarship_Award__c a : olds) {
                if (a.Status__c == 'Finalized') { sup.add(new Scholarship_Award__c(Id = a.Id, Status__c = 'Superseded', Award_Key__c = null)); }
            }
            update sup;
            note = ' The earlier revision was replaced (awards already applied to a fee were left as they are).';
        }

        Integer population = cands.size();
        Integer tier = Math.max(1, Integer.valueOf(Math.ceil(population * tierPct / 100)));
        Scholarship_Run__c run = new Scholarship_Run__c(Intake__c = intakeId, Term__c = termId, Semester_No__c = semesterNo,
            Revision_No__c = revision, Population__c = population, Tier_Size__c = tier, Status__c = 'Finalized',
            Finalized_At__c = System.now(), Run_Key__c = runKey, Input_Fingerprint__c = fingerprint);
        CBUtil.nameIfWritable(run, 'Scholarship S' + semesterNo + ' r' + revision);
        insert run;

        List<Scholarship_Award__c> awards = new List<Scholarship_Award__c>();
        Map<Id, Cand> awardCand = new Map<Id, Cand>();
        for (Integer i = 0; i < cands.size(); i++) {
            Cand c = cands[i];
            Integer rank = i + 1;
            if (!c.clean || rank > 2 * tier) { continue; }
            Scholarship_Award__c a = new Scholarship_Award__c(Run__c = run.Id, Semester_Enrollment__c = c.se.Id, Rank__c = rank,
                SGPA_Snapshot__c = c.se.SGPA__c, Rate_Percent__c = rank <= tier ? rate1 : rate2, Status__c = 'Finalized',
                Quality_Points__c = c.qp, Counted_Credits__c = c.credits, Award_Key__c = 'AWD|' + run.Id + '|' + c.se.Id);
            CBUtil.nameIfWritable(a, 'Award rank ' + rank);
            awards.add(a);
        }
        insert awards;
        for (Scholarship_Award__c a : awards) { awardCand.put(a.Id, byId.get(a.Semester_Enrollment__c)); }

        Integer applied = applyToExistingCharges(awards, byId, semesterNo + 1);
        for (Scholarship_Award__c a : awards) {
            Contact st = byId.get(a.Semester_Enrollment__c).se.Program_Enrollment__r.Student__r;
            if (st.Email != null) {
                NotificationService.queueOne(new NotificationService.Request('Scholarship', byId.get(a.Semester_Enrollment__c).se.Program_Enrollment__r.Student__c, st.Email,
                    'You have won a merit scholarship',
                    'Hello ' + st.FirstName + ',\n\nCongratulations! You ranked ' + Integer.valueOf(a.Rank__c) + ' in semester ' + semesterNo
                    + ' and have been awarded a ' + a.Rate_Percent__c + '% tuition discount on your next semester fee.', 'SCH|' + a.Id));
            }
        }
        return 'Scholarship run done (revision ' + revision + '): ' + awards.size() + ' awards from ' + population + ' students (tier size ' + tier + ').'
            + (applied > 0 ? ' ' + applied + ' existing fee(s) were discounted now.' : '') + note;
    }

    /** Discounts next-semester charges that already exist. Returns how many were discounted. */
    private static Integer applyToExistingCharges(List<Scholarship_Award__c> awards, Map<Id, Cand> byId, Integer nextSemNo) {
        Set<Id> peIds = new Set<Id>();
        for (Scholarship_Award__c a : awards) { peIds.add(byId.get(a.Semester_Enrollment__c).se.Program_Enrollment__c); }
        Map<Id, Id> nextSeByPe = new Map<Id, Id>();
        for (Semester_Enrollment__c n : [SELECT Id, Program_Enrollment__c FROM Semester_Enrollment__c WHERE Program_Enrollment__c IN :peIds AND Semester_No__c = :nextSemNo]) {
            nextSeByPe.put(n.Program_Enrollment__c, n.Id);
        }
        Set<String> keys = new Set<String>();
        for (Id seId : nextSeByPe.values()) { keys.add('SEM|' + seId); }
        Map<String, Student_Charge__c> charges = new Map<String, Student_Charge__c>();
        for (Student_Charge__c c : [SELECT Id, Gross_Amount__c, Discount_Amount__c, Status__c, Charge_Key__c FROM Student_Charge__c WHERE Charge_Key__c IN :keys]) {
            charges.put(c.Charge_Key__c, c);
        }
        List<Student_Charge__c> updCharges = new List<Student_Charge__c>();
        List<Scholarship_Award__c> updAwards = new List<Scholarship_Award__c>();
        for (Scholarship_Award__c a : awards) {
            Id pe = byId.get(a.Semester_Enrollment__c).se.Program_Enrollment__c;
            Id nextSe = nextSeByPe.get(pe);
            if (nextSe == null) { continue; }
            Student_Charge__c c = charges.get('SEM|' + nextSe);
            if (c == null || c.Status__c != 'Open' || (c.Discount_Amount__c != null && c.Discount_Amount__c > 0)) { continue; }
            updCharges.add(new Student_Charge__c(Id = c.Id, Discount_Amount__c = (c.Gross_Amount__c * a.Rate_Percent__c / 100).setScale(2, RoundingMode.HALF_UP)));
            updAwards.add(new Scholarship_Award__c(Id = a.Id, Status__c = 'Applied'));
        }
        update updCharges;
        update updAwards;
        return updCharges.size();
    }

    /** Used by FinanceService when it creates a semester charge: the unapplied award earned in the previous semester, if any. */
    public static Scholarship_Award__c pendingAward(Id nextSemesterEnrollmentId, Integer nextSemesterNo) {
        List<Semester_Enrollment__c> n = [SELECT Program_Enrollment__c FROM Semester_Enrollment__c WHERE Id = :nextSemesterEnrollmentId];
        if (n.isEmpty()) { return null; }
        Integer prev = nextSemesterNo - 1;
        Id pe = n[0].Program_Enrollment__c;
        List<Scholarship_Award__c> a = [SELECT Id, Rate_Percent__c FROM Scholarship_Award__c
                                        WHERE Status__c = 'Finalized' AND Semester_Enrollment__r.Program_Enrollment__c = :pe
                                          AND Semester_Enrollment__r.Semester_No__c = :prev ORDER BY Rank__c ASC LIMIT 1];
        return a.isEmpty() ? null : a[0];
    }
}