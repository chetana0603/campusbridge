public class CBApplicantApplicationSummaryDTO {
        @AuraEnabled public Id applicationId { get; set; }
        @AuraEnabled public String applicationNumber { get; set; }
        @AuraEnabled public String programName { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public String correctionReason { get; set; }
        @AuraEnabled public Datetime correctionDeadline { get; set; }
        @AuraEnabled public Datetime submittedAt { get; set; }
        @AuraEnabled public Boolean evidenceVerified { get; set; }
        @AuraEnabled public Boolean canEdit { get; set; }
        @AuraEnabled public Id offerId { get; set; }
        @AuraEnabled public String offerStatus { get; set; }
        @AuraEnabled public Datetime offerDeadline { get; set; }
}