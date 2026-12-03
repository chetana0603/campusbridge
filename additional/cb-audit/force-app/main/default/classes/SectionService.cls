/**
 * SectionService - class sections and roll numbers, given automatically when an intake's roster closes.
 * 1. Takes the active students of the intake in the same alphabetical order used for SRNs.
 * 2. Splits them into the fewest sections of at most "size" students (A, B, C...), as evenly as possible.
 * 3. Gives each student a roll number 1, 2, 3... inside their section.
 * 4. Semester registration then puts the student in that section's course offerings.
 * 5. Safe to run twice: once anyone in the intake has a section, nothing is changed.
 */
public with sharing class SectionService {

    public static final Integer DEFAULT_SIZE = 60;

    public static String assign(Id intakeId, Integer size) {
        if (size == null || size < 1) { size = DEFAULT_SIZE; }
        List<Program_Enrollment__c> all = [SELECT Id, Class_Section__c FROM Program_Enrollment__c WHERE Intake__c = :intakeId AND Status__c = 'Active'
                                           ORDER BY Student__r.LastName, Student__r.FirstName, Id];
        if (all.isEmpty()) { return 'No active students to place in sections.'; }
        for (Program_Enrollment__c p : all) { if (p.Class_Section__c != null) { return 'Sections were already assigned, so nothing was changed.'; } }

        Integer n = all.size();
        Integer sections = (Integer) Math.ceil(Decimal.valueOf(n) / size);
        Integer base = n / sections;
        Integer extra = Math.mod(n, sections);              // the first "extra" sections take one more student
        Integer at = 0;
        List<String> summary = new List<String>();
        for (Integer s = 0; s < sections; s++) {
            String code = String.fromCharArray(new List<Integer>{ 65 + Math.mod(s, 26) });
            Integer count = base + (s < extra ? 1 : 0);
            for (Integer r = 1; r <= count; r++) {
                all[at].Class_Section__c = code;
                all[at].Roll_No__c = r;
                at++;
            }
            summary.add(code + ' (' + count + ')');
        }
        update all;
        return 'Sections assigned: ' + String.join(summary, ', ') + '.';
    }
}