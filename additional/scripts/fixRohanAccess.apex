Id userId = '005dL00001tUKu1QAG';
Id accountId = '001dL00002e8FWWQA2';

List<AccountShare> existing = [
    SELECT Id, AccountAccessLevel
    FROM AccountShare
    WHERE AccountId = :accountId
    AND UserOrGroupId = :userId
    AND RowCause = 'Manual'
];

if (existing.isEmpty()) {
    insert new AccountShare(
        AccountId = accountId,
        UserOrGroupId = userId,
        AccountAccessLevel = 'Edit',
        RowCause = Schema.AccountShare.RowCause.Manual
    );
    System.debug('Created Account Edit share for Rohan.');
} else {
    AccountShare share = existing[0];
    share.AccountAccessLevel = 'Edit';
    update share;
    System.debug('Updated existing Account share for Rohan.');
}