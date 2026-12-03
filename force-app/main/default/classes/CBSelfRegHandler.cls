/**
 * CBSelfRegHandler - runs when someone signs up on the CampusBridge portal.
 * 1. Takes the name and email they typed on the sign-up page.
 * 2. Makes an Account for them (an Experience Cloud user must hang off an Account + Contact), owned by an internal user with a role.
 * 3. Creates the portal user (and their Contact) with the CB Portal User profile.
 * 4. Gives the new user the CB_Applicant permission set a moment later (a separate background step, because users and permission sets cannot be saved together).
 * 5. Staff move them to CB_Student later, once they are enrolled.
 */
global without sharing class CBSelfRegHandler implements Auth.ConfigurableSelfRegHandler {

    global Id createUser(Id accountId, Id profileId, Map<SObjectField, String> registrationAttributes, String password) {
        try {
            return doCreate(profileId, registrationAttributes, password);
        } catch (Auth.DiscoveryCustomErrorException e) {
            throw e;                                    // our own friendly messages go through unchanged
        } catch (Exception e) {
            // show the real reason on the sign-up page instead of "something went wrong"
            throw new Auth.DiscoveryCustomErrorException('Sign-up problem: ' + e.getTypeName() + ' - ' + e.getMessage() + ' (line ' + e.getLineNumber() + ')');
        }
    }

    private static Id doCreate(Id profileId, Map<SObjectField, String> registrationAttributes, String password) {
        Map<String, String> a = new Map<String, String>();
        for (SObjectField f : registrationAttributes.keySet()) { a.put(f.getDescribe().getName().toLowerCase(), registrationAttributes.get(f)); }

        String email = a.get('email');
        if (String.isBlank(email)) { throw new Auth.DiscoveryCustomErrorException('Please enter your email address.'); }
        email = email.trim().toLowerCase();
        String first = a.containsKey('firstname') ? a.get('firstname') : '';
        String last = a.containsKey('lastname') ? a.get('lastname') : '';
        if (String.isBlank(last)) { last = email.substringBefore('@'); }
        if (!String.isBlank(first)) { first = first.trim(); }
        last = last.trim();

        if (![SELECT Id FROM User WHERE Username = :email LIMIT 1].isEmpty()) {
            throw new Auth.DiscoveryCustomErrorException('An account with this email already exists. Please log in instead.');
        }

        Id owner = ownerId();
        Id useProfile = profileId != null ? profileId : [SELECT Id FROM Profile WHERE Name = 'CB Portal User' LIMIT 1].Id;
        Account acc = new Account(Name = ((first + ' ' + last).trim() + ' (Portal)'), OwnerId = owner);
        insert acc;

        User u = new User(Username = email, Email = email, FirstName = first, LastName = last,
            Alias = ((String.isBlank(first) ? '' : first.left(1)) + last).left(8), CommunityNickname = email.substringBefore('@').left(30) + String.valueOf(Math.abs(Crypto.getRandomInteger())).left(5),
            ProfileId = useProfile, TimeZoneSidKey = 'Asia/Kolkata', LocaleSidKey = 'en_IN', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US');
        Id userId = Site.createExternalUser(u, acc.Id, password);
        grantApplicant(userId);
        return userId;
    }

    /** An internal user with a role must own the Account (portal Accounts cannot be owned by the guest user). */
    private static Id ownerId() {
        List<User> o = [SELECT Id FROM User WHERE IsActive = true AND UserRole.DeveloperName = 'CB_Registrar' LIMIT 1];
        if (o.isEmpty()) { o = [SELECT Id FROM User WHERE IsActive = true AND UserRoleId != null AND Profile.Name = 'System Administrator' LIMIT 1]; }
        return o.isEmpty() ? null : o[0].Id;
    }

    @future
    private static void grantApplicant(Id userId) {
        if (userId == null) { return; }
        Set<Id> have = new Set<Id>();
        for (PermissionSetAssignment a : [SELECT PermissionSetId FROM PermissionSetAssignment WHERE AssigneeId = :userId]) { have.add(a.PermissionSetId); }
        List<PermissionSetAssignment> add = new List<PermissionSetAssignment>();
        for (PermissionSet ps : [SELECT Id FROM PermissionSet WHERE Name IN ('CB_Applicant', 'CB_Person_Details')]) {
            if (!have.contains(ps.Id)) { add.add(new PermissionSetAssignment(AssigneeId = userId, PermissionSetId = ps.Id)); }
        }
        if (!add.isEmpty()) { insert add; }
    }
}