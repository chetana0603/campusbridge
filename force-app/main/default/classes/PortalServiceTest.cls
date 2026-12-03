@isTest(SeeAllData=true)
private class PortalServiceTest {

    @isTest static void staffWithoutAContactIsTold() {
        try { PortalService.submitApplication(null, 50, null); System.assert(false, 'should have stopped'); }
        catch (PortalService.PortalException e) { System.assert(e.getMessage().contains('portal users'), e.getMessage()); }
    }

    @isTest static void anApplicationIsFiledOnceAndNeedsAScore() {
        List<Admission_Pool__c> pools = [SELECT Id, Program_Intake__c FROM Admission_Pool__c LIMIT 1];
        if (pools.isEmpty()) { return; }
        update new Program_Intake__c(Id = pools[0].Program_Intake__c, Applications_Open__c = System.now().addDays(-1), Applications_Close__c = System.now().addDays(5));
        Contact c = new Contact(LastName = 'PortalTest');
        insert c;
        try { PortalService.submitApplication(pools[0].Id, null, c.Id); System.assert(false, 'score is required'); } catch (PortalService.PortalException e) { System.assert(e.getMessage().contains('score')); }
        String first = PortalService.submitApplication(pools[0].Id, 80, c.Id);
        System.assert(first.startsWith('Application submitted'), first);
        String again = PortalService.submitApplication(pools[0].Id, 80, c.Id);
        System.assert(again.startsWith('You already applied'), again);
        System.assertEquals(1, [SELECT COUNT() FROM Application__c WHERE Applicant__c = :c.Id]);
    }

    @isTest static void aFullApplicationNeedsTheApplicantDetails() {
        List<Admission_Pool__c> pools = [SELECT Id, Program_Intake__c FROM Admission_Pool__c LIMIT 1];
        if (pools.isEmpty()) { return; }
        update new Program_Intake__c(Id = pools[0].Program_Intake__c, Applications_Open__c = System.now().addDays(-1), Applications_Close__c = System.now().addDays(5));
        Contact c = new Contact(LastName = 'PortalDetails');
        insert c;
        PortalService.Details d = new PortalService.Details();
        try { PortalService.submitApplication(pools[0].Id, 80, c.Id, d); System.assert(false, 'details required'); }
        catch (PortalService.PortalException e) { System.assert(e.getMessage().contains('date of birth'), e.getMessage()); }
        d.birthdate = Date.today().addYears(-18); d.phone = '9999999999'; d.guardianName = 'G'; d.guardianPhone = '8888888888';
        d.previousInstitution = 'Test School'; d.board = 'CBSE'; d.qualifyingExam = 'Class 12'; d.passingYear = 2026; d.category = 'General';
        String ok = PortalService.submitApplication(pools[0].Id, 80, c.Id, d);
        System.assert(ok.startsWith('Application submitted'), ok);
        System.assertEquals('Test School', [SELECT Previous_Institution__c FROM Application__c WHERE Applicant__c = :c.Id].Previous_Institution__c);
        System.assertEquals('G', [SELECT Guardian_Name__c FROM Contact WHERE Id = :c.Id].Guardian_Name__c);
    }

    @isTest static void aClaimIsOnlyCreditedWhenFinanceApproves() {
        String r1 = 'T1-' + System.currentTimeMillis();
        Contact c = new Contact(LastName = 'PortalPay');
        insert c;
        Student_Charge__c ch = new Student_Charge__c(Student__c = c.Id, Gross_Amount__c = 1000, Discount_Amount__c = 0, Due_Date__c = Date.today().addDays(10), Status__c = 'Open', Category__c = 'Other');
        insert ch;
        try { PortalService.claimPayment(ch.Id, 400, 'Bank', null, c.Id); System.assert(false, 'receipt required'); } catch (PortalService.PortalException e) { System.assert(e.getMessage().contains('receipt')); }
        try { PortalService.claimPayment(ch.Id, 5000, 'Bank', r1, c.Id); System.assert(false, 'too much'); } catch (PortalService.PortalException e) { System.assert(e.getMessage().contains('between')); }
        PortalService.claimPayment(ch.Id, 400, 'Bank', r1, c.Id);
        Payment__c claim = [SELECT Id, Status__c FROM Payment__c WHERE Student__c = :c.Id];
        System.assertEquals('Draft', claim.Status__c);
        System.assertEquals(1000, FinanceService.outstanding([SELECT Id, Gross_Amount__c, Discount_Amount__c FROM Student_Charge__c WHERE Id = :ch.Id]), 'a claim alone credits nothing');
        PortalService.verifyClaim(claim.Id, true);
        System.assertEquals(600, FinanceService.outstanding([SELECT Id, Gross_Amount__c, Discount_Amount__c FROM Student_Charge__c WHERE Id = :ch.Id]));
        System.assertEquals('Posted', [SELECT Status__c FROM Payment__c WHERE Student__c = :c.Id].Status__c);
    }

    @isTest static void aRejectedClaimCreditsNothing() {
        String r2 = 'T2-' + System.currentTimeMillis();
        Contact c = new Contact(LastName = 'PortalReject');
        insert c;
        Student_Charge__c ch = new Student_Charge__c(Student__c = c.Id, Gross_Amount__c = 500, Discount_Amount__c = 0, Due_Date__c = Date.today().addDays(10), Status__c = 'Open', Category__c = 'Other');
        insert ch;
        PortalService.claimPayment(ch.Id, 500, 'Card', r2, c.Id);
        Payment__c claim = [SELECT Id FROM Payment__c WHERE Student__c = :c.Id];
        PortalService.verifyClaim(claim.Id, false);
        System.assertEquals('Reversed', [SELECT Status__c FROM Payment__c WHERE Id = :claim.Id].Status__c);
        System.assertEquals(500, FinanceService.outstanding([SELECT Id, Gross_Amount__c, Discount_Amount__c FROM Student_Charge__c WHERE Id = :ch.Id]));
    }
}