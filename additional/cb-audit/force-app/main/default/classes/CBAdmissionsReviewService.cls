public with sharing class CBAdmissionsReviewService {

    public class ReviewException extends Exception {}

    private static void requireAdmissions() {
        Integer assigned = [
            SELECT COUNT()
            FROM PermissionSetAssignment
            WHERE AssigneeId = :UserInfo.getUserId()
              AND PermissionSet.Name = 'CB_Admissions'
        ];

        if (assigned == 0) {
            throw new ReviewException(
                'Only an authorized Admissions Officer can review applications.'
            );
        }
    }

    private static Application__c loadApplication(Id appId) {
        List<Application__c> rows = [
            SELECT Id, Name, Pool__c, Status__c,
                   Applicant__c, Applicant__r.FirstName,
                   Applicant__r.LastName, Applicant__r.Email,
                   Applicant__r.Birthdate, Applicant__r.Phone,
                   Applicant__r.Guardian_Name__c,
                   Applicant__r.Guardian_Phone__c,
                   Merit_Value__c, Previous_Institution__c,
                   Board_or_University__c, Qualifying_Exam__c,
                   Passing_Year__c, Category__c,
                   Evidence_Verified__c, Submitted_At__c
            FROM Application__c
            WHERE Id = :appId
            LIMIT 1 FOR UPDATE
        ];

        if (rows.isEmpty()) {
            throw new ReviewException(
                'Application not found or access denied.'
            );
        }
        return rows[0];
    }

    @AuraEnabled(cacheable=true)
    public static List<CBAdmissionsReviewDTO> getReviewQueue() {
        requireAdmissions();

        List<CBAdmissionsReviewDTO> result =
            new List<CBAdmissionsReviewDTO>();

        for (Application__c a : [
            SELECT Id, Name, Status__c, Reason__c,
                   Submitted_At__c, Correction_Due_At__c,
                   Evidence_Verified__c,
                   Applicant__r.Name,
                   Pool__r.Program_Intake__r.Name
            FROM Application__c
            WHERE Status__c IN ('Submitted', 'Needs Correction')
            ORDER BY Submitted_At__c ASC NULLS LAST
            LIMIT 200
        ]) {
            CBAdmissionsReviewDTO item =
                new CBAdmissionsReviewDTO();

            item.applicationId = a.Id;
            item.applicationNumber = a.Name;
            item.applicantName = a.Applicant__r.Name;
            item.intakeName =
                a.Pool__r.Program_Intake__r.Name;
            item.status = a.Status__c;
            item.reason = a.Reason__c;
            item.submittedAt = a.Submitted_At__c;
            item.correctionDeadline = a.Correction_Due_At__c;
            item.evidenceVerified = a.Evidence_Verified__c;

            result.add(item);
        }

        return result;
    }

    @AuraEnabled
    public static String requestCorrection(
        Id applicationId,
        String reason,
        Datetime deadline
    ) {
        requireAdmissions();

        if (String.isBlank(reason) ||
            reason.trim().length() > 255) {
            throw new ReviewException(
                'Enter a correction reason of up to 255 characters.'
            );
        }

        if (deadline == null || deadline <= System.now()) {
            throw new ReviewException(
                'Select a correction deadline in the future.'
            );
        }

        Application__c a = loadApplication(applicationId);

        if (a.Status__c != 'Submitted' ||
            a.Evidence_Verified__c == true) {
            throw new ReviewException(
                'Only unverified submitted applications can be returned.'
            );
        }

        Datetime nowTime = System.now();

        update new Application__c(
            Id = a.Id,
            Status__c = 'Needs Correction',
            Reason__c = reason.trim(),
            Correction_Due_At__c = deadline,
            Evidence_Verified__c = false,
            Stage_Entered_At__c = nowTime
        );

        NotificationService.queueOne(
            new NotificationService.Request(
                'Application',
                a.Id,
                a.Applicant__r.Email,
                'CampusBridge: Application correction required',
                'Dear ' + a.Applicant__r.FirstName +
                ',\n\nYour application requires a correction.\n\n' +
                'Reason: ' + reason.trim() +
                '\nDeadline: ' + deadline.format('dd MMM yyyy') +
                '\n\nSign in to CampusBridge to correct and resubmit.',
                'CORRECTION|' + a.Id + '|' +
                    String.valueOf(nowTime.getTime())
            )
        );

        return 'Application returned to the applicant for correction.';
    }

    @AuraEnabled
    public static String verifyEvidence(Id applicationId) {
        requireAdmissions();

        Application__c a = loadApplication(applicationId);

        if (a.Status__c != 'Submitted' ||
            a.Evidence_Verified__c == true) {
            throw new ReviewException(
                'This application is not awaiting evidence verification.'
            );
        }

        // An officer cannot verify an application with missing
        // essential personal or academic information.
        if (String.isBlank(a.Applicant__r.FirstName) ||
            String.isBlank(a.Applicant__r.LastName) ||
            String.isBlank(a.Applicant__r.Email) ||
            a.Applicant__r.Birthdate == null ||
            String.isBlank(a.Applicant__r.Phone) ||
            String.isBlank(a.Applicant__r.Guardian_Name__c) ||
            String.isBlank(a.Applicant__r.Guardian_Phone__c) ||
            String.isBlank(a.Previous_Institution__c) ||
            String.isBlank(a.Board_or_University__c) ||
            String.isBlank(a.Qualifying_Exam__c) ||
            a.Passing_Year__c == null ||
            String.isBlank(a.Category__c) ||
            a.Merit_Value__c == null) {
            throw new ReviewException(
                'Application details are incomplete. Request a correction.'
            );
        }

        Integer files = [
            SELECT COUNT()
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :a.Id
        ];

        if (files == 0) {
            throw new ReviewException(
                'No supporting evidence is attached to this application.'
            );
        }

        update new Application__c(
            Id = a.Id,
            Evidence_Verified__c = true,
            Evidence_Verified_At__c = System.now(),
            Evidence_Verified_By__c = UserInfo.getUserId(),
            Correction_Due_At__c = null,
            Reason__c = null
        );

        // Reuse the existing eligibility screening service.
        // This can mark the application Eligible, Rejected,
        // or Needs Correction according to merit rules.
        String screeningResult =
            ScreeningService.screenPool(a.Pool__c);

        return 'Evidence verified. ' + screeningResult;
    }
}