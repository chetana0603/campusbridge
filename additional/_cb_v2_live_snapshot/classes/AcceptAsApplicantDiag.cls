@IsTest(SeeAllData=true)
private class AcceptAsApplicantDiag {
    @IsTest static void run() {
        User u = [SELECT Id, ContactId FROM User WHERE Id = '005dL00001tUKu0'];
        String outcome = 'OK';
        System.runAs(u) {
            try {
                AdmissionActions.Req r = new AdmissionActions.Req();
                r.decision = 'Accept';
                AdmissionRespondAction.respond(new List<AdmissionActions.Req>{ r });
            } catch (Exception e) {
                outcome = 'FAILED ' + e.getTypeName() + ': ' + e.getMessage() + ' | STACK: ' + e.getStackTraceString();
            }
        }
        System.assert(outcome.startsWith('OK'), outcome);
    }
}