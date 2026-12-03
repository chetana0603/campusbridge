public without sharing class ZProbe {
    public static String go(Id offerId) {
        String o = '';
        try {
            List<Admission_Offer__c> r = [SELECT Id, Status__c FROM Admission_Offer__c WHERE Id = :offerId LIMIT 1];
            o += 'read=' + r.size() + ' | ';
            if (!r.isEmpty()) {
                try { update r[0]; o += 'updateNoChange=OK | '; } catch (Exception e) { o += 'updateNoChange ERR ' + e.getMessage() + ' | '; }
                try { r[0].Accepted_At__c = System.now(); update r[0]; o += 'updateField=OK | '; } catch (Exception e) { o += 'updateField ERR ' + e.getMessage() + ' | '; }
            }
        } catch (Exception e) { o += 'ERR ' + e.getMessage() + ' | '; }
        return o;
    }
}