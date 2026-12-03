/** ScholarshipRunAction - the button "CB Run Scholarship" (on a Program Intake). Problems come back as a plain message. */
public with sharing class ScholarshipRunAction {
    public class Req {
        @InvocableVariable(label='Intake Id') public Id intakeId;
        @InvocableVariable(label='Term Id') public Id termId;
        @InvocableVariable(label='Semester Number') public Integer semesterNo;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Run Scholarship' description='Ranks a semester by SGPA and awards the top tiers a tuition discount')
    public static List<Res> run(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try { x.message = ScholarshipService.run(r.intakeId, r.termId, r.semesterNo); x.success = true; }
            catch (ScholarshipService.ScholarshipException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}