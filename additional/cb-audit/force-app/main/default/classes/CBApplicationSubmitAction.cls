public with sharing class CBApplicationSubmitAction {
    public class Request {
        @InvocableVariable(label='Applicant ID' required=true)
        public Id applicantId;

        @InvocableVariable(label='Admission Pool ID' required=true)
        public Id poolId;

        @InvocableVariable(label='Merit Value' required=true)
        public Decimal meritValue;
    }

    public class Result {
        @InvocableVariable(label='Success')
        public Boolean success;

        @InvocableVariable(label='Application ID')
        public Id applicationId;

        @InvocableVariable(label='Message')
        public String message;
    }

    private static Result outcome(Boolean ok, Id recordId, String detail) {
        Result r = new Result();
        r.success = ok;
        r.applicationId = recordId;
        r.message = detail;
        return r;
    }

    @InvocableMethod(
        label='Submit Admission Application'
        description='Checks the running Admissions user and creates a submitted application with protected fields.'
    )
    public static List<Result> submit(List<Request> requests) {
        List<Result> results = new List<Result>();
        if (requests == null || requests.isEmpty()) {
            return results;
        }

        // A custom permission alone is not enough: also verify the user's CRUD/FLS.
        Boolean authorized = FeatureManagement.checkPermission('CB_Review_Application');
        Boolean canCreate = Application__c.SObjectType.getDescribe().isCreateable()
            && Application__c.Applicant__c.getDescribe().isCreateable()
            && Application__c.Pool__c.getDescribe().isCreateable()
            && Application__c.Merit_Value__c.getDescribe().isCreateable()
            && Application__c.Status__c.getDescribe().isCreateable();

        if (!authorized || !canCreate) {
            for (Request ignored : requests) {
                results.add(outcome(false, null, 'You are not authorized to submit applications.'));
            }
            return results;
        }

        Set<Id> applicantIds = new Set<Id>();
        Set<Id> poolIds = new Set<Id>();
        for (Request r : requests) {
            results.add(outcome(false, null, 'Unable to submit this application.'));
            if (r != null && r.applicantId != null && r.poolId != null) {
                applicantIds.add(r.applicantId);
                poolIds.add(r.poolId);
            }
        }

        // WITH USER_MODE ensures the selected person and pool are visible to this user.
        Map<Id, Contact> visibleApplicants = new Map<Id, Contact>([
            SELECT Id FROM Contact
            WHERE Id IN :applicantIds
            WITH USER_MODE
        ]);
        Map<Id, Admission_Pool__c> visiblePools = new Map<Id, Admission_Pool__c>([
            SELECT Id, Program_Intake__c, Capacity__c, Minimum_Eligible__c, Maximum_Eligible__c
            FROM Admission_Pool__c
            WHERE Id IN :poolIds
            WITH USER_MODE
        ]);

        Set<Id> intakeIds = new Set<Id>();
        for (Admission_Pool__c pool : visiblePools.values()) {
            if (pool.Program_Intake__c != null) intakeIds.add(pool.Program_Intake__c);
        }
        Map<Id, Program_Intake__c> visibleIntakes = new Map<Id, Program_Intake__c>([
            SELECT Id, Status__c, Capacity__c, Applications_Open__c, Applications_Close__c
            FROM Program_Intake__c
            WHERE Id IN :intakeIds
            WITH USER_MODE
        ]);

        // Serialize submit operations for the same intake, then recheck in this transaction.
        // The stored unique Application_Key__c is the final database duplicate guard.
        if (!intakeIds.isEmpty()) {
            List<Program_Intake__c> lockedRows = [
                SELECT Id FROM Program_Intake__c
                WHERE Id IN :intakeIds
                WITH SYSTEM_MODE
                FOR UPDATE
            ];
        }

        Set<String> possibleKeys = new Set<String>();
        for (Request r : requests) {
            if (r == null || r.applicantId == null || r.poolId == null) continue;
            Admission_Pool__c pool = visiblePools.get(r.poolId);
            if (pool != null && pool.Program_Intake__c != null) {
                possibleKeys.add(String.valueOf(r.applicantId) + '-' + String.valueOf(pool.Program_Intake__c));
            }
        }

        // Restricted read: only the key and ID, never merit, evidence or personal details.
        Set<String> existingKeys = new Set<String>();
        if (!possibleKeys.isEmpty()) {
            for (Application__c existing : [
                SELECT Application_Key__c FROM Application__c
                WHERE Application_Key__c IN :possibleKeys
                WITH SYSTEM_MODE
            ]) {
                existingKeys.add(existing.Application_Key__c);
            }
        }

        DateTime atTime = System.now();
        Set<String> keysWithinCall = new Set<String>();
        List<Application__c> toCreate = new List<Application__c>();
        List<Integer> resultIndexes = new List<Integer>();

        for (Integer i = 0; i < requests.size(); i++) {
            Request r = requests[i];
            if (r == null || r.applicantId == null || r.poolId == null || r.meritValue == null) {
                results[i].message = 'Select an applicant and pool and enter a merit value.';
                continue;
            }
            if (!visibleApplicants.containsKey(r.applicantId)) {
                results[i].message = 'The selected applicant is not accessible.';
                continue;
            }
            Admission_Pool__c pool = visiblePools.get(r.poolId);
            if (pool == null || pool.Program_Intake__c == null) {
                results[i].message = 'The admission pool is not accessible.';
                continue;
            }
            Program_Intake__c intake = visibleIntakes.get(pool.Program_Intake__c);
            if (intake == null || intake.Status__c != 'Open' ||
                intake.Applications_Open__c == null || intake.Applications_Close__c == null ||
                atTime < intake.Applications_Open__c || atTime >= intake.Applications_Close__c) {
                results[i].message = 'This intake is not open for applications.';
                continue;
            }
            if (pool.Capacity__c == null || pool.Capacity__c <= 0 ||
                (pool.Minimum_Eligible__c != null && r.meritValue < pool.Minimum_Eligible__c) ||
                (pool.Maximum_Eligible__c != null && r.meritValue > pool.Maximum_Eligible__c)) {
                results[i].message = 'Merit is outside the admission pool eligibility range.';
                continue;
            }

            String key = String.valueOf(r.applicantId) + '-' + String.valueOf(pool.Program_Intake__c);
            if (existingKeys.contains(key) || keysWithinCall.contains(key)) {
                results[i].message = 'An application already exists for this applicant and intake.';
                continue;
            }
            keysWithinCall.add(key);

            // Only these expected fields are elevated. User input cannot set status or keys.
            toCreate.add(new Application__c(
                Applicant__c = r.applicantId,
                Pool__c = r.poolId,
                Merit_Value__c = r.meritValue,
                Evidence_Verified__c = false,
                Status__c = 'Submitted',
                Submitted_At__c = atTime,
                Stage_Entered_At__c = atTime,
                Application_Key__c = key
            ));
            resultIndexes.add(i);
        }

        if (!toCreate.isEmpty()) {
            // Narrow elevation: CRUD/FLS bypass only for protected system-written fields.
            // Sharing is still applied by the class's 'with sharing' declaration.
            List<Database.SaveResult> writes = Database.insert(toCreate, false, AccessLevel.SYSTEM_MODE);
            for (Integer j = 0; j < writes.size(); j++) {
                Integer resultIndex = resultIndexes[j];
                if (writes[j].isSuccess()) {
                    results[resultIndex] = outcome(true, writes[j].getId(), 'Application submitted.');
                } else {
                    // Never expose exception internals to ordinary staff.
                    results[resultIndex].message =
                        'Could not save the application. Check for an existing application or contact Admissions support.';
                }
            }
        }
        return results;
    }
}