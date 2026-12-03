/** FinanceServiceTest - charges from the fee schedule, payments, and automatic enrollment on payment. */
@IsTest
private class FinanceServiceTest {

    @TestSetup
    static void makeData() {
        Campus__c campus = new Campus__c(Name = 'Fin Campus', Code__c = 'FC', Active__c = true);
        insert campus;
        Department__c dept = new Department__c(Name = 'Fin Dept', Code__c = 'FD', Active__c = true);
        insert dept;
        Program__c prog = new Program__c(Name = 'Fin Program', Code__c = 'FP', Department__c = dept.Id, Level__c = 'UG', Duration_Semester__c = 8, Active__c = true);
        insert prog;
        Curriculum_Version__c cur = new Curriculum_Version__c(Name = 'Fin Curriculum', Program__c = prog.Id, Version_Code__c = 'V1',
            Status__c = 'Published', Academic_Policy_Code__c = 'UG_Default_2026', Version_Key__c = 'FP|V1');
        insert cur;
        Program_Intake__c intake = new Program_Intake__c(Name = 'Fin Intake', Curriculum__c = cur.Id, Campus__c = campus.Id,
            Entry_Year__c = 2026, Intake_Code__c = 'FIN-2026', Capacity__c = 10, Status__c = 'Open');
        insert intake;
        Admission_Pool__c pool = new Admission_Pool__c(Program_Intake__c = intake.Id, Route_Code__c = 'GEN', Capacity__c = 2,
            Ranking_Direction__c = 'Higher First', Minimum_Eligible__c = 40, Maximum_Eligible__c = 100, Pool_Key__c = 'FIN-POOL');
        insert pool;
        insert new Fee_Schedule__c(Amount__c = 100000, Category__c = 'Tuition', Curriculum__c = cur.Id, Semester_No__c = 1,
            Status__c = 'Published', Valid_From__c = Date.today().addDays(-30));
        Contact c = new Contact(FirstName = 'Fin', LastName = 'Applicant', Email = 'finapplicant@example.com');
        insert c;
        insert new Application__c(Pool__c = pool.Id, Applicant__c = c.Id, Merit_Value__c = 90, Evidence_Verified__c = true, Status__c = 'Eligible',
            Submitted_At__c = System.now().addDays(-5), Stage_Entered_At__c = System.now(), Application_Key__c = c.Id + '-' + intake.Id);
    }

    private static Admission_Offer__c acceptedOffer() {
        AdmissionService.allocate([SELECT Id FROM Admission_Pool__c].Id);
        Admission_Offer__c o = [SELECT Id FROM Admission_Offer__c];
        AdmissionService.accept(o.Id);
        return o;
    }

    @IsTest
    static void acceptingAnOfferCreatesTheTuitionChargeOnce() {
        Admission_Offer__c o = acceptedOffer();
        AdmissionService.accept(o.Id);          // repeat
        List<Student_Charge__c> cs = [SELECT Gross_Amount__c, Status__c, Category__c, Due_Date__c FROM Student_Charge__c];
        System.assertEquals(1, cs.size());
        System.assertEquals(100000, cs[0].Gross_Amount__c);
        System.assertEquals('Open', cs[0].Status__c);
        System.assertEquals('Tuition', cs[0].Category__c);
    }

    @IsTest
    static void payingInInstallmentsEnrollsTheStudentWhenFullyPaid() {
        Admission_Offer__c o = acceptedOffer();
        Id chargeId = [SELECT Id FROM Student_Charge__c].Id;
        String first = FinanceService.recordPayment(chargeId, 40000, 'Bank', 'RCPT-1');
        System.assert(first.contains('Still owed: 60000'), first);
        System.assertEquals('Part Paid', [SELECT Status__c FROM Student_Charge__c].Status__c);
        System.assertEquals(0, [SELECT COUNT() FROM Program_Enrollment__c], 'Not enrolled until the fee is fully paid');
        String second = FinanceService.recordPayment(chargeId, 60000, 'Bank', 'RCPT-2');
        System.assert(second.contains('Enrollment was completed'), second);
        System.assertEquals('Paid', [SELECT Status__c FROM Student_Charge__c].Status__c);
        System.assertEquals(1, [SELECT COUNT() FROM Program_Enrollment__c]);
        System.assertEquals('Enrolled', [SELECT Status__c FROM Admission_Offer__c WHERE Id = :o.Id].Status__c);
        System.assertNotEquals(null, [SELECT Personal_registration_no__c FROM Contact WHERE LastName = 'Applicant'].Personal_registration_no__c);
    }

    @IsTest
    static void theSameReceiptIsNeverBookedTwice() {
        acceptedOffer();
        Id chargeId = [SELECT Id FROM Student_Charge__c].Id;
        FinanceService.recordPayment(chargeId, 30000, 'Cash', 'RCPT-X');
        String again = FinanceService.recordPayment(chargeId, 30000, 'Cash', 'RCPT-X');
        System.assert(again.contains('already recorded'), again);
        System.assertEquals(1, [SELECT COUNT() FROM Payment__c]);
        System.assertEquals(1, [SELECT COUNT() FROM Payment_Allocation__c]);
    }

    @IsTest
    static void overpaymentAndZeroPaymentAreRefused() {
        acceptedOffer();
        Id chargeId = [SELECT Id FROM Student_Charge__c].Id;
        Boolean over = false;
        try { FinanceService.recordPayment(chargeId, 100001, 'Bank', 'R1'); } catch (FinanceService.FinanceException e) { over = e.getMessage().contains('more than'); }
        System.assert(over);
        Boolean zero = false;
        try { FinanceService.recordPayment(chargeId, 0, 'Bank', 'R2'); } catch (FinanceService.FinanceException e) { zero = e.getMessage().contains('more than zero'); }
        System.assert(zero);
        System.assertEquals(0, [SELECT COUNT() FROM Payment__c]);
    }

    @IsTest
    static void paymentAfterTheEnrollmentDeadlineIsSavedButNotEnrolled() {
        Admission_Offer__c o = acceptedOffer();
        update new Admission_Offer__c(Id = o.Id, Enroll_By__c = System.now().addHours(-1));
        String msg = FinanceService.recordPayment([SELECT Id FROM Student_Charge__c].Id, null, 'Card', 'LATE-1');
        System.assert(msg.contains('could not be completed'), msg);
        System.assertEquals('Paid', [SELECT Status__c FROM Student_Charge__c].Status__c);
        System.assertEquals(0, [SELECT COUNT() FROM Program_Enrollment__c]);
    }

    @IsTest
    static void noFeeScheduleMeansNoChargeAndNothingBreaks() {
        delete [SELECT Id FROM Fee_Schedule__c];
        acceptedOffer();
        System.assertEquals(0, [SELECT COUNT() FROM Student_Charge__c]);
        System.assertEquals('Accepted', [SELECT Status__c FROM Admission_Offer__c].Status__c);
    }

    @IsTest
    static void theButtonActionPaysTheFullBalanceWhenAmountIsBlank() {
        acceptedOffer();
        PaymentRecordAction.Req r = new PaymentRecordAction.Req();
        r.chargeId = [SELECT Id FROM Student_Charge__c].Id;
        r.method = 'Bank';
        r.receipt = 'ACT-1';
        List<PaymentRecordAction.Res> res = PaymentRecordAction.run(new List<PaymentRecordAction.Req>{r});
        System.assertEquals(true, res[0].success, res[0].message);
        System.assertEquals(1, [SELECT COUNT() FROM Program_Enrollment__c]);
    }
}