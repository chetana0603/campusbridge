/** ExamWithdrawAction - the button behind "CB Withdraw Exam". */
public with sharing class ExamWithdrawAction {
    @InvocableMethod(label='CB Withdraw Exam' description='Withdraws an exam booking and releases the seat')
    public static List<ExamActions.Res> withdraw(List<ExamActions.Req> reqs) {
        List<ExamActions.Res> out = new List<ExamActions.Res>();
        for (ExamActions.Req r : reqs) {
            ExamActions.Res x = new ExamActions.Res();
            try { x.message = ExamService.withdraw(r.examRegId, r.reason); x.success = true; }
            catch (ExamService.ExamException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}