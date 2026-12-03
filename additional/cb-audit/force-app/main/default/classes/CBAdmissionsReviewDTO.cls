public class CBAdmissionsReviewDTO {
    @AuraEnabled public Id applicationId { get; set; }
    @AuraEnabled public String applicationNumber { get; set; }
    @AuraEnabled public String applicantName { get; set; }
    @AuraEnabled public String intakeName { get; set; }
    @AuraEnabled public String status { get; set; }
    @AuraEnabled public String reason { get; set; }
    @AuraEnabled public Datetime submittedAt { get; set; }
    @AuraEnabled public Datetime correctionDeadline { get; set; }
    @AuraEnabled public Boolean evidenceVerified { get; set; }
}