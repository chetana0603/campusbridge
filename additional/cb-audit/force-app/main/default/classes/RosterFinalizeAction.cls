/** RosterFinalizeAction - the optional button "CB Finalize Roster" (on a Program Intake). Same check the hourly job runs. */
public with sharing class RosterFinalizeAction {
    @InvocableMethod(label='CB Finalize Roster' description='Pass a Program Intake Id; closes the roster and issues SRNs when every offer is settled')
    public static List<AdmissionActions.Res> finalizeRoster(List<AdmissionActions.Req> reqs) {
        List<AdmissionActions.Res> out = new List<AdmissionActions.Res>();
        for (AdmissionActions.Req r : reqs) {
            AdmissionActions.Res x = new AdmissionActions.Res();
            x.message = RosterService.finalizeIfDone(r.recordId);
            out.add(x);
        }
        return out;
    }
}