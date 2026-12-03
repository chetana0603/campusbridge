public with sharing class ApplicantPortalController {

    @TestVisible
    private static Id testContactId;

    private static Id currentContactId() {
        if (Test.isRunningTest() && testContactId != null) {
            return testContactId;
        }

        User u = [
            SELECT ContactId, IsPortalEnabled
            FROM User
            WHERE Id = :UserInfo.getUserId()
            LIMIT 1
        ];

        if (!u.IsPortalEnabled || u.ContactId == null) {
            throw new AuraHandledException(
                'Please sign in to your CampusBridge applicant account.'
            );
        }

        return u.ContactId;
    }

    public class ApplicantProfile {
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

    @AuraEnabled(cacheable=true)
    public static ApplicantProfile getMyProfile() {
        Id cid = currentContactId();

        Contact c = [
            SELECT FirstName, LastName, Email, Birthdate, Phone,
                   Gender__c, Nationality__c,
                   Guardian_Name__c, Guardian_Phone__c
            FROM Contact
            WHERE Id = :cid
            LIMIT 1
        ];

        ApplicantProfile p = new ApplicantProfile();
        p.firstName = c.FirstName;
        p.lastName = c.LastName;
        p.email = c.Email;
        p.birthdate = c.Birthdate;
        p.phone = c.Phone;
        p.gender = c.Gender__c;
        p.nationality = c.Nationality__c;
        p.guardianName = c.Guardian_Name__c;
        p.guardianPhone = c.Guardian_Phone__c;
        return p;
    }

    public class PoolOption {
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

    @AuraEnabled(cacheable=true)
    public static List<PoolOption> getOpenPools() {
        currentContactId();

        Datetime nowTime = System.now();
        List<PoolOption> result = new List<PoolOption>();

        for (Admission_Pool__c p : [
            SELECT Id, Name, Route_Code__c,
                   Minimum_Eligible__c, Maximum_Eligible__c,
                   Program_Intake__c,
                   Program_Intake__r.Name,
                   Program_Intake__r.Applications_Close__c,
                   Program_Intake__r.Curriculum__r.Program__r.Name
            FROM Admission_Pool__c
            WHERE Program_Intake__r.Status__c = 'Open'
              AND Program_Intake__r.Applications_Open__c <= :nowTime
              AND Program_Intake__r.Applications_Close__c > :nowTime
              AND Capacity__c > 0
            ORDER BY Program_Intake__r.Name, Route_Code__c
            LIMIT 100
        ]) {
            PoolOption option = new PoolOption();
            option.poolId = p.Id;
            option.intakeId = p.Program_Intake__c;
            option.programName =
                p.Program_Intake__r.Curriculum__r.Program__r.Name;
            option.intakeName = p.Program_Intake__r.Name;
            option.routeName = p.Name;
            option.routeCode = p.Route_Code__c;
            option.minimumScore = p.Minimum_Eligible__c;
            option.maximumScore = p.Maximum_Eligible__c;
            option.deadline =
                p.Program_Intake__r.Applications_Close__c;

            result.add(option);
        }

        return result;
    }

    public class ApplicationSummary {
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

    @AuraEnabled(cacheable=true)
    public static List<ApplicationSummary> getMyApplications() {
        Id cid = currentContactId();

        List<Application__c> apps = [
            SELECT Id, Name, Status__c, Reason__c,
                   Submitted_At__c, Correction_Due_At__c,
                   Evidence_Verified__c,
                   Pool__r.Program_Intake__r.Name
            FROM Application__c
            WHERE Applicant__c = :cid
            ORDER BY CreatedDate DESC
            LIMIT 100
        ];

        Set<Id> appIds = new Set<Id>();
        for (Application__c a : apps) {
            appIds.add(a.Id);
        }

        Map<Id, Admission_Offer__c> offers =
            new Map<Id, Admission_Offer__c>();

        if (!appIds.isEmpty()) {
            for (Admission_Offer__c o : [
                SELECT Id, Application__c, Status__c,
                       Accept_By__c, Issued_At__c
                FROM Admission_Offer__c
                WHERE Application__c IN :appIds
                ORDER BY Issued_At__c ASC
            ]) {
                offers.put(o.Application__c, o);
            }
        }

        List<ApplicationSummary> result =
            new List<ApplicationSummary>();

        for (Application__c a : apps) {
            ApplicationSummary item = new ApplicationSummary();
            item.applicationId = a.Id;
            item.applicationNumber = a.Name;
            item.programName = a.Pool__r.Program_Intake__r.Name;
            item.status = a.Status__c;
            item.correctionReason = a.Reason__c;
            item.correctionDeadline = a.Correction_Due_At__c;
            item.submittedAt = a.Submitted_At__c;
            item.evidenceVerified = a.Evidence_Verified__c;

            item.canEdit =
                a.Status__c == 'Draft'
                || (
                    a.Status__c == 'Submitted'
                    && a.Evidence_Verified__c != true
                )
                || (
                    a.Status__c == 'Needs Correction'
                    && (
                        a.Correction_Due_At__c == null
                        || a.Correction_Due_At__c >= System.now()
                    )
                );

            Admission_Offer__c o = offers.get(a.Id);
            if (o != null) {
                item.offerId = o.Id;
                item.offerStatus = o.Status__c;
                item.offerDeadline = o.Accept_By__c;
            }

            result.add(item);
        }

        return result;
    }
}
