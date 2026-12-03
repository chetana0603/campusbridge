public class CBApplicantProfileDTO {
        @AuraEnabled public String firstName { get; set; }
        @AuraEnabled public String lastName { get; set; }
        @AuraEnabled public String email { get; set; }
        @AuraEnabled public Date birthdate { get; set; }
        @AuraEnabled public String phone { get; set; }
        @AuraEnabled public String gender { get; set; }
        @AuraEnabled public String nationality { get; set; }
        @AuraEnabled public String guardianName { get; set; }
        @AuraEnabled public String guardianPhone { get; set; }
}