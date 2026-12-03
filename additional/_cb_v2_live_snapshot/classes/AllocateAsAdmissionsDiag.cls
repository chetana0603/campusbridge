/** Diagnostic only: runs the real allocation as the Admissions Tester. Rolled back; safe to delete afterwards. */
@IsTest(SeeAllData=true)
private class AllocateAsAdmissionsDiag {
    @IsTest static void runAsAdmissionsTester() {
        List<User> us = [SELECT Id FROM User WHERE Username = 'chetanav@gmail.com' OR Email = 'chetanav@gmail.com' LIMIT 1];
        System.assertEquals(1, us.size(), 'Admissions Tester user not found');
        Id pid = [SELECT Id FROM Admission_Pool__c WHERE Name = 'CSE 2026 GENERAL' LIMIT 1].Id;
        String outcome;
        System.runAs(us[0]) {
            try { outcome = 'OK: ' + AdmissionService.allocate(pid); }
            catch (Exception e) { outcome = 'FAILED ' + e.getTypeName() + ': ' + e.getMessage() + ' | STACK: ' + e.getStackTraceString(); }
        }
        System.assert(outcome.startsWith('OK'), outcome);
    }
}