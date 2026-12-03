/** ResultOpenMarkingAction - the button "CB Open Marking" on an Exam Sitting. Business problems come back as a plain message, not a crash. */
public with sharing class ResultOpenMarkingAction {
    @InvocableMethod(label='CB Open Marking' description='Creates result sheets for every booked student and closes the exam')
    public static List<AdmissionActions.Res> run(List<AdmissionActions.Req> reqs) {
        List<AdmissionActions.Res> out = new List<AdmissionActions.Res>();
        for (AdmissionActions.Req req : reqs) {
            AdmissionActions.Res res = new AdmissionActions.Res();
            try { res.message = ResultService.openMarking(req.recordId); }
            catch (ResultService.ResultException e) { res.message = e.getMessage(); }
            out.add(res);
        }
        return out;
    }
}