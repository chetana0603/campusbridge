public with sharing class EnrollmentCompleteAction {
    @InvocableMethod(label='CB Complete Enrollment' description='Pass an accepted Admission Offer Id')
    public static List<AdmissionActions.Res> complete(List<AdmissionActions.Req> reqs) {
        List<AdmissionActions.Res> out = new List<AdmissionActions.Res>();
        for (AdmissionActions.Req r : reqs) {
            Id peId = EnrollmentService.completeEnrollment(r.recordId);
            AdmissionActions.Res x = new AdmissionActions.Res(); x.message = 'Enrolled: ' + peId; out.add(x);
        }
        return out;
    }
}