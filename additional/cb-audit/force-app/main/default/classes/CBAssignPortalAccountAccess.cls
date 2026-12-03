public without sharing class CBAssignPortalAccountAccess
    implements Queueable {

    private List<Id> userIds;

    public CBAssignPortalAccountAccess(List<Id> ids) {
        userIds = ids;
    }

    public void execute(QueueableContext context) {

        Map<Id, Id> accountByUser = new Map<Id, Id>();
        Set<Id> accountIds = new Set<Id>();
        Set<Id> eligibleIds = new Set<Id>();

        for (User u : [
            SELECT Id, Profile.Name, ContactId,
                   Contact.AccountId
            FROM User
            WHERE Id IN :userIds
            AND IsActive = true
            AND ContactId != null
        ]) {
            if (u.Profile.Name != 'CB Portal User' ||
                u.Contact.AccountId == null) continue;

            eligibleIds.add(u.Id);
            accountByUser.put(u.Id, u.Contact.AccountId);
            accountIds.add(u.Contact.AccountId);
        }

        if (accountIds.isEmpty()) return;

        Set<Id> safeAccounts = new Set<Id>();

        for (AggregateResult ar : [
            SELECT AccountId aid, COUNT(Id) total
            FROM Contact
            WHERE AccountId IN :accountIds
            GROUP BY AccountId
        ]) {
            if ((Integer) ar.get('total') == 1) {
                safeAccounts.add((Id) ar.get('aid'));
            }
        }

        if (safeAccounts.isEmpty()) return;

        Set<String> existing = new Set<String>();

        for (AccountShare s : [
            SELECT AccountId, UserOrGroupId
            FROM AccountShare
            WHERE AccountId IN :safeAccounts
            AND UserOrGroupId IN :eligibleIds
            AND RowCause = 'Manual'
        ]) {
            existing.add(
                String.valueOf(s.AccountId) + ':' +
                String.valueOf(s.UserOrGroupId)
            );
        }

        List<AccountShare> shares = new List<AccountShare>();

        for (Id uid : accountByUser.keySet()) {
            Id aid = accountByUser.get(uid);

            if (!safeAccounts.contains(aid)) continue;

            String key = String.valueOf(aid) + ':' +
                         String.valueOf(uid);

            if (existing.contains(key)) continue;

            shares.add(new AccountShare(
                AccountId = aid,
                UserOrGroupId = uid,
                AccountAccessLevel = 'Edit',
                OpportunityAccessLevel = 'None',
                CaseAccessLevel = 'None',
                RowCause = Schema.AccountShare.RowCause.Manual
            ));
        }

        if (!shares.isEmpty()) {
            Database.SaveResult[] results =
                Database.insert(shares, false);

            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    System.debug(LoggingLevel.ERROR,
                        'Sharing failed for ' +
                        shares[i].UserOrGroupId + ': ' +
                        results[i].getErrors()[0].getMessage());
                }
            }
        }
    }
}