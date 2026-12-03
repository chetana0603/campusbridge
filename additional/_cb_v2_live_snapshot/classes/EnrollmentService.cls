/**
 * EnrollmentService - turns an accepted offer into a student.
 *  completeEnrollment(offer)  gives the applicant a PRN (once, ever), creates the Program Enrollment,
 *                             marks the offer and application Enrolled and sends the welcome email
 *  finalizeRoster(intake)     when enrollment closes: gives every enrolled student an SRN in alphabetical order
 * Both are safe to run twice: the Program Enrollment is keyed on its offer, and PRN/SRN are only given when empty.
 */
public with sharing class EnrollmentService {

    public class EnrollmentException extends Exception {}

    public static Id completeEnrollment(Id offerId) {
        Admission_Offer__c o = [SELECT Id, Status__c, Enroll_By__c, Application__c FROM Admission_Offer__c WHERE Id = :offerId FOR UPDATE];
        String key = 'OFFER|' + o.Id;
        List<Program_Enrollment__c> existing = [SELECT Id FROM Program_Enrollment__c WHERE Origin_Key__c = :key];
        if (!existing.isEmpty()) { return existing[0].Id; }                         // already enrolled
        if (o.Status__c != 'Accepted') { throw new EnrollmentException('Only an accepted offer can be enrolled (this one is ' + o.Status__c + ').'); }
        if (o.Enroll_By__c < System.now()) { throw new EnrollmentException('The enrollment deadline has passed.'); }

        Application__c a = [SELECT Id, Pool__r.Program_Intake__c, Applicant__c FROM Application__c WHERE Id = :o.Application__c];
        Program_Intake__c intake = [SELECT Id, Entry_Year__c, Campus__r.Code__c, Curriculum__r.Program__r.Duration_Semester__c
                                    FROM Program_Intake__c WHERE Id = :a.Pool__r.Program_Intake__c];
        Contact c = [SELECT Id, FirstName, Email, Personal_registration_no__c FROM Contact WHERE Id = :a.Applicant__c FOR UPDATE];
        Integer year = Integer.valueOf(intake.Entry_Year__c);

        if (String.isBlank(c.Personal_registration_no__c)) {                         // PRN is given once and never changes
            Integer serial = IdentifierService.reserve(IdentifierService.prnScope(intake.Campus__r.Code__c, year), 1)[0];
            c.Personal_registration_no__c = IdentifierService.formatPrn(intake.Campus__r.Code__c, year, serial);
            update c;
        }
        Date starts = Date.newInstance(year, 8, 1);
        Integer semesters = intake.Curriculum__r.Program__r.Duration_Semester__c == null ? 8 : Integer.valueOf(intake.Curriculum__r.Program__r.Duration_Semester__c);
        Program_Enrollment__c pe = new Program_Enrollment__c(Student__c = c.Id, Intake__c = intake.Id, Origin_Offer__c = o.Id,
            Origin_Key__c = key, Enrollment_type__c = 'Primary', Status__c = 'Active',
            Starts_On__c = starts, Ends_On__c = starts.addMonths(6 * semesters));
        insert pe;
        PortalRoleGrant.enqueue(c.Id);
        o.Status__c = 'Enrolled';
        update o;
        update new Application__c(Id = a.Id, Status__c = 'Enrolled');
        NotificationService.queueOne(new NotificationService.Request('Enrollment', pe.Id, c.Email, 'Welcome to CampusBridge',
            'Dear ' + c.FirstName + ',\n\nYou are enrolled. Your registration number (PRN) is ' + c.Personal_registration_no__c
            + '.\n\nCampusBridge Admissions', 'ENROLL|' + pe.Id));
        return pe.Id;
    }

    /** Closes enrollment for an intake and gives SRNs, alphabetical by surname then first name. Returns how many were issued. */
    public static Integer finalizeRoster(Id intakeId) {
        Program_Intake__c intake = [SELECT Id, Entry_Year__c, Status__c, Roster_Finalized_At__c, Campus__r.Code__c,
                                    Curriculum__r.Program__r.Code__c, Curriculum__r.Program__r.Level__c
                                    FROM Program_Intake__c WHERE Id = :intakeId FOR UPDATE];
        List<Program_Enrollment__c> todo = [SELECT Id FROM Program_Enrollment__c WHERE Intake__c = :intakeId AND SRN__c = null
                                            AND Status__c = 'Active' ORDER BY Student__r.LastName, Student__r.FirstName];
        if (!todo.isEmpty()) {
            Integer year = Integer.valueOf(intake.Entry_Year__c);
            String campus = intake.Campus__r.Code__c, level = intake.Curriculum__r.Program__r.Level__c, prog = intake.Curriculum__r.Program__r.Code__c;
            List<Integer> serials = IdentifierService.reserve(IdentifierService.srnScope(campus, level, year, prog), todo.size());
            for (Integer i = 0; i < todo.size(); i++) {
                todo[i].SRN__c = IdentifierService.formatSrn(campus, level, year, prog, serials[i]);
                todo[i].SRN_Assigned_At__c = System.now();
            }
            update todo;
        }
        intake.Status__c = 'Enrollment Closed';
        if (intake.Roster_Finalized_At__c == null) { intake.Roster_Finalized_At__c = System.now(); }
        update intake;
        SectionService.assign(intakeId, SectionService.DEFAULT_SIZE);      // class sections and roll numbers, once the roster is final
        return todo.size();
    }
}