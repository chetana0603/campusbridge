/** PortalActions - the three buttons the portal flows call. Problems come back as a plain message, never an error screen. */
public with sharing class PortalActions {

    public class Req {
        @InvocableVariable(label='Admission Pool Id') public Id poolId;
        @InvocableVariable(label='Score') public Decimal merit;
        @InvocableVariable(label='Charge Id') public Id chargeId;
        @InvocableVariable(label='Amount (blank = full balance)') public Decimal amount;
        @InvocableVariable(label='Method') public String method;
        @InvocableVariable(label='Receipt Reference') public String receipt;
        @InvocableVariable(label='Payment Id') public Id paymentId;
        @InvocableVariable(label='Approve (true) or Reject (false)') public Boolean approve;
        @InvocableVariable(label='Contact Id (staff demos only)') public Id contactId;
        @InvocableVariable(label='Date of Birth') public Date birthdate;
        @InvocableVariable(label='Phone') public String phone;
        @InvocableVariable(label='Gender') public String gender;
        @InvocableVariable(label='Nationality') public String nationality;
        @InvocableVariable(label='Guardian Name') public String guardianName;
        @InvocableVariable(label='Guardian Phone') public String guardianPhone;
        @InvocableVariable(label='Previous School or College') public String previousInstitution;
        @InvocableVariable(label='Board or University') public String board;
        @InvocableVariable(label='Qualifying Exam') public String qualifyingExam;
        @InvocableVariable(label='Passing Year') public Integer passingYear;
        @InvocableVariable(label='Admission Category') public String category;
        @InvocableVariable(label='Statement of Purpose') public String statement;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Submit Application' description='Files the logged-in person\'s application to an admission pool')
    public static List<Res> submit(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try {
                PortalService.Details d = new PortalService.Details();
                d.birthdate = r.birthdate; d.phone = r.phone; d.gender = r.gender; d.nationality = r.nationality;
                d.guardianName = r.guardianName; d.guardianPhone = r.guardianPhone; d.previousInstitution = r.previousInstitution;
                d.board = r.board; d.qualifyingExam = r.qualifyingExam; d.passingYear = r.passingYear; d.category = r.category; d.statement = r.statement;
                x.message = PortalService.submitApplication(r.poolId, r.merit, r.contactId, d); x.success = true;
            }
            catch (Exception e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}