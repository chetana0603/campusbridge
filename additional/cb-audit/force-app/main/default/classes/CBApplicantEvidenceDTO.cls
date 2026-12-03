public class CBApplicantEvidenceDTO {
    @AuraEnabled public Id documentId { get; set; }
    @AuraEnabled public String title { get; set; }
    @AuraEnabled public String extension { get; set; }
    @AuraEnabled public Datetime uploadedAt { get; set; }
    @AuraEnabled public Boolean uploadedByMe { get; set; }
}