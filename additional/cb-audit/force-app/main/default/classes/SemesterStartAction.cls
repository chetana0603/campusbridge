/**
 * SemesterStartAction - the button behind "CB Start Semester" on an Academic Term record.
 * Counts the Active students, starts the batch (one student per run) and tells the user what happens next.
 */
public with sharing class SemesterStartAction {
    @InvocableMethod(label='CB Start Semester' description='Registers every active student for the next semester of this term')
    public static List<AdmissionActions.Res> run(List<AdmissionActions.Req> reqs) {
        List<AdmissionActions.Res> out = new List<AdmissionActions.Res>();
        for (AdmissionActions.Req req : reqs) {
            AdmissionActions.Res res = new AdmissionActions.Res();
            Integer n = [SELECT COUNT() FROM Program_Enrollment__c WHERE Status__c = 'Active' AND Enrollment_type__c = 'Primary'];
            Database.executeBatch(new SemesterStartBatch(req.recordId), 1);
            res.message = 'Semester start has begun for ' + n + ' active students. It takes a minute. Students over the backlog limit are marked Blocked on their Semester Enrollment.';
            out.add(res);
        }
        return out;
    }
}