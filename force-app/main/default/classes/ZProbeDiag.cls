@IsTest(SeeAllData=true)
private class ZProbeDiag {
    @IsTest static void run() {
        User u = [SELECT Id FROM User WHERE Id = '005dL00001tUKu0'];
        String o = '';
        System.runAs(u) { o = 'NEW-CLASS: ' + ZProbe.go('a0UdL000006pw8DUAQ'); }
        System.assert(false, o);
    }
}