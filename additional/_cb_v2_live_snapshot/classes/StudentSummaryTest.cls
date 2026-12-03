/** StudentSummaryTest - the summary reads correctly, also for a student with nothing yet, and the REST endpoint answers 200, 400 and 404. */
@IsTest(SeeAllData=true)
private class StudentSummaryTest {

    @IsTest
    static void aStudentWithNoEnrolmentStillGetsAShortSummary() {
        Contact c = new Contact(FirstName = 'Sum', LastName = 'Mary', Email = 'summary@example.com');
        insert c;
        StudentSummaryService.Summary s = StudentSummaryController.getSummary(c.Id);
        System.assertEquals('Sum Mary', s.name);
        System.assertEquals(0, s.feesDue);
        System.assertEquals(null, s.srn);
        System.assertEquals(0, s.exams.size());
    }

    @IsTest
    static void anEnrolledStudentShowsEnrolmentAndOutstandingFees() {
        List<Program_Enrollment__c> pes = [SELECT Student__c, SRN__c, Intake__r.Intake_Code__c FROM Program_Enrollment__c WHERE Status__c = 'Active' LIMIT 1];
        if (pes.isEmpty()) { return; }
        insert new Student_Charge__c(Student__c = pes[0].Student__c, Category__c = 'Other', Gross_Amount__c = 1000, Discount_Amount__c = 100,
            Due_Date__c = Date.today().addDays(5), Status__c = 'Open', Charge_Key__c = 'SUMTEST|1');
        StudentSummaryService.Summary s = StudentSummaryService.forContact(pes[0].Student__c);
        System.assertEquals(pes[0].Intake__r.Intake_Code__c, s.intake);
        System.assertEquals(pes[0].SRN__c, s.srn);
        System.assert(s.feesDue >= 900, 'The new 900 balance is included: ' + s.feesDue);
    }

    @IsTest
    static void unknownContactReturnsNull() {
        System.assertEquals(null, StudentSummaryService.forContact('003000000000000AAA'));
    }

    private static RestResponse call(String uri) {
        RestRequest req = new RestRequest();
        req.requestURI = uri;
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = new RestResponse();
        StudentSummaryApi.getSummary();
        return RestContext.response;
    }

    @IsTest
    static void restEndpointAnswersByContactId() {
        Contact c = new Contact(FirstName = 'Rest', LastName = 'Student', Email = 'rest@example.com');
        insert c;
        RestResponse r = call('/services/apexrest/campusbridge/student/' + c.Id);
        System.assertEquals(200, r.statusCode);
        System.assert(r.responseBody.toString().contains('Rest Student'));
    }

    @IsTest
    static void restEndpointReturns404And400() {
        System.assertEquals(404, call('/services/apexrest/campusbridge/student/NO-SUCH-PRN').statusCode);
        System.assertEquals(400, call('/services/apexrest/campusbridge/student/').statusCode);
    }
}