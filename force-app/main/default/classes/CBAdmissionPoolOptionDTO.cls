public class CBAdmissionPoolOptionDTO {
        @AuraEnabled public Id poolId { get; set; }
        @AuraEnabled public Id intakeId { get; set; }
        @AuraEnabled public String programName { get; set; }
        @AuraEnabled public String intakeName { get; set; }
        @AuraEnabled public String routeName { get; set; }
        @AuraEnabled public String routeCode { get; set; }
        @AuraEnabled public Decimal minimumScore { get; set; }
        @AuraEnabled public Decimal maximumScore { get; set; }
        @AuraEnabled public Datetime deadline { get; set; }
}