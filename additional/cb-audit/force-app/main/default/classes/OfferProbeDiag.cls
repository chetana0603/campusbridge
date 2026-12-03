@IsTest(SeeAllData=true)
private without sharing class OfferProbeDiag {
    @IsTest static void run() {
        User u = [SELECT Id, ContactId FROM User WHERE Id = '005dL00001tUKu0'];
        Id cid = u.ContactId;
        String o = '';
        System.runAs(u) {
            try { o += 'J exactLookupQuery=' + [SELECT Id, Status__c, Accept_By__c, Issued_At__c, Application__r.Pool__r.Name, Application__r.Pool__r.Program_Intake__r.Name FROM Admission_Offer__c WHERE Application__r.Applicant__c = :cid ORDER BY Issued_At__c DESC NULLS LAST LIMIT 5].size() + ' | '; } catch (Exception e) { o += 'J ERR ' + e.getMessage() + ' | '; }
            try { o += 'K withIssuedAt=' + [SELECT Id, Issued_At__c FROM Admission_Offer__c WHERE Application__r.Applicant__c = :cid].size() + ' | '; } catch (Exception e) { o += 'K ERR ' + e.getMessage() + ' | '; }
            try { o += 'L orderBy+limit=' + [SELECT Id FROM Admission_Offer__c WHERE Application__r.Applicant__c = :cid ORDER BY Issued_At__c DESC NULLS LAST LIMIT 5].size() + ' | '; } catch (Exception e) { o += 'L ERR ' + e.getMessage() + ' | '; }
            try { o += 'M poolName=' + [SELECT Id, Application__r.Pool__r.Name FROM Admission_Offer__c WHERE Application__r.Applicant__c = :cid].size() + ' | '; } catch (Exception e) { o += 'M ERR ' + e.getMessage() + ' | '; }
            try { o += 'N plain=' + [SELECT Id FROM Admission_Offer__c WHERE Application__r.Applicant__c = :cid].size() + ' | '; } catch (Exception e) { o += 'N ERR ' + e.getMessage() + ' | '; }
            try { o += 'O allOffers=' + [SELECT Id FROM Admission_Offer__c].size() + ' | '; } catch (Exception e) { o += 'O ERR ' + e.getMessage() + ' | '; }
            try { o += 'P applications=' + [SELECT Id FROM Application__c WHERE Applicant__c = :cid].size() + ' | '; } catch (Exception e) { o += 'P ERR ' + e.getMessage() + ' | '; }
            try { o += 'Q describeFound=' + PortalOfferAction.describe(cid).found + ' | '; } catch (Exception e) { o += 'Q ERR ' + e.getMessage() + ' | '; }
            try { o += 'R describeAgain=' + PortalOfferAction.describe(cid).found + ' | '; } catch (Exception e) { o += 'R ERR ' + e.getMessage() + ' | '; }
        }
        System.assert(false, o);
    }
}