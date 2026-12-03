public without sharing class CBApplicantEvidenceService {

    @TestVisible
    private static Id testContactId;

    private static Id applicantContact() {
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
                'Sign in to your applicant account.'
            );
        }

        return u.ContactId;
    }

    private static Application__c ownedApplication(
        Id applicationId, Boolean lockRecord
    ) {
        Id contactId = applicantContact();

        if (applicationId == null) {
            throw new AuraHandledException(
                'Choose an application first.'
            );
        }

        List<Application__c> records;

        if (lockRecord) {
            records = [
                SELECT Id, Applicant__c, Status__c,
                       Evidence_Verified__c, Correction_Due_At__c
                FROM Application__c
                WHERE Id = :applicationId
                  AND Applicant__c = :contactId
                LIMIT 1 FOR UPDATE
            ];
        } else {
            records = [
                SELECT Id, Applicant__c, Status__c,
                       Evidence_Verified__c, Correction_Due_At__c
                FROM Application__c
                WHERE Id = :applicationId
                  AND Applicant__c = :contactId
                LIMIT 1
            ];
        }

        if (records.isEmpty()) {
            throw new AuraHandledException(
                'Application not found or access denied.'
            );
        }

        return records[0];
    }

    private static void requireEditable(Application__c a) {
        Boolean allowed =
            a.Evidence_Verified__c != true
            && (
                a.Status__c == 'Draft'
                || a.Status__c == 'Submitted'
                || (
                    a.Status__c == 'Needs Correction'
                    && (
                        a.Correction_Due_At__c == null
                        || a.Correction_Due_At__c >= System.now()
                    )
                )
            );

        if (!allowed) {
            throw new AuraHandledException(
                'Document changes are no longer allowed for this application.'
            );
        }
    }

    @AuraEnabled
    public static void linkEvidence(
        Id applicationId, Id contentDocumentId
    ) {
        Application__c app =
            ownedApplication(applicationId, true);

        requireEditable(app);

        if (contentDocumentId == null) {
            throw new AuraHandledException(
                'Upload a document first.'
            );
        }

        List<ContentDocument> documents = [
            SELECT Id, CreatedById, FileExtension
            FROM ContentDocument
            WHERE Id = :contentDocumentId
            LIMIT 1
        ];

        if (documents.isEmpty()
            || documents[0].CreatedById != UserInfo.getUserId()) {
            throw new AuraHandledException(
                'You can only attach files uploaded by your own account.'
            );
        }

        String ext = documents[0].FileExtension == null
            ? ''
            : documents[0].FileExtension.toLowerCase();

        Set<String> allowedTypes = new Set<String>{
            'pdf', 'png', 'jpg', 'jpeg'
        };

        if (!allowedTypes.contains(ext)) {
            throw new AuraHandledException(
                'Only PDF, PNG and JPEG evidence files are supported.'
            );
        }

        Integer existing = [
            SELECT COUNT()
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :app.Id
              AND ContentDocumentId = :contentDocumentId
        ];

        if (existing != 0) {
            return;
        }

        insert new ContentDocumentLink(
            LinkedEntityId = app.Id,
            ContentDocumentId = contentDocumentId,
            ShareType = 'V',
            Visibility = 'AllUsers'
        );
    }

    @AuraEnabled(cacheable=true)
    public static List<CBApplicantEvidenceDTO> getMyEvidence(
        Id applicationId
    ) {
        Application__c app =
            ownedApplication(applicationId, false);

        List<CBApplicantEvidenceDTO> results =
            new List<CBApplicantEvidenceDTO>();

        for (ContentDocumentLink link : [
            SELECT ContentDocumentId,
                   ContentDocument.Title,
                   ContentDocument.FileExtension,
                   ContentDocument.CreatedDate,
                   ContentDocument.CreatedById
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :app.Id
            LIMIT 100
        ]) {
            CBApplicantEvidenceDTO item =
                new CBApplicantEvidenceDTO();

            item.documentId = link.ContentDocumentId;
            item.title = link.ContentDocument.Title;
            item.extension = link.ContentDocument.FileExtension;
            item.uploadedAt = link.ContentDocument.CreatedDate;
            item.uploadedByMe =
                link.ContentDocument.CreatedById ==
                    UserInfo.getUserId();

            results.add(item);
        }

        return results;
    }
}