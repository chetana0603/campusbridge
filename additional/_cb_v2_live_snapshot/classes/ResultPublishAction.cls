/** ResultPublishAction - the button "CB Publish Results" on an Exam Sitting. Business problems come back as a plain message, not a crash. */
public with sharing class ResultPublishAction {
    @InvocableMethod(label='CB Publish Results' description='Grades every draft result of this exam and updates SGPA and CGPA')
    public static List<AdmissionActions.Res> run(List<AdmissionActions.Req> reqs) {
        List<AdmissionActions.Res> out = new List<AdmissionActions.Res>();
        for (AdmissionActions.Req req : reqs) {
            AdmissionActions.Res res = new AdmissionActions.Res();
            try { res.message = ResultService.publish(req.recordId); }
            catch (ResultService.ResultException e) { res.message = e.getMessage(); }
            out.add(res);
        }
        return out;
    }
}