/** ExamActions - the two buttons behind the exam flows: "CB Book Exam" and "CB Withdraw Exam". */
public with sharing class ExamActions {
    public class Req {
        @InvocableVariable(label='Course Registration Id') public Id courseRegId;
        @InvocableVariable(label='Exam Sitting Id') public Id sittingId;
        @InvocableVariable(label='Exam Booking Id') public Id examRegId;
        @InvocableVariable(label='Reason') public String reason;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Book Exam' description='Books an exam seat and issues the hall ticket')
    public static List<Res> book(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try { x.message = ExamService.book(r.courseRegId, r.sittingId); x.success = true; }
            catch (ExamService.ExamException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}