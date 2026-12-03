public class CBApplicantFormDTO {
    @AuraEnabled public Id applicationId { get; set; }
    @AuraEnabled public Id poolId { get; set; }
    @AuraEnabled public String status { get; set; }

    @AuraEnabled public String firstName { get; set; }
    @AuraEnabled public String lastName { get; set; }
    @AuraEnabled public String email { get; set; }
    @AuraEnabled public Date birthdate { get; set; }
    @AuraEnabled public String phone { get; set; }
    @AuraEnabled public String gender { get; set; }
    @AuraEnabled public String nationality { get; set; }
    @AuraEnabled public String guardianName { get; set; }
    @AuraEnabled public String guardianPhone { get; set; }

    @AuraEnabled public String previousInstitution { get; set; }
    @AuraEnabled public String board { get; set; }
    @AuraEnabled public String qualifyingExam { get; set; }
    @AuraEnabled public Integer passingYear { get; set; }
    @AuraEnabled public String category { get; set; }
    @AuraEnabled public String statement { get; set; }
    @AuraEnabled public Decimal merit { get; set; }

    @AuraEnabled public Datetime submittedAt { get; set; }
    @AuraEnabled public String correctionReason { get; set; }
    @AuraEnabled public Datetime correctionDeadline { get; set; }
}