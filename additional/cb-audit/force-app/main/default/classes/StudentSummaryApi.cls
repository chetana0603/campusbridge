/**
 * StudentSummaryApi - read-only REST endpoint for the student summary.
 * GET /services/apexrest/campusbridge/student/<PRN or Contact Id>
 * Returns the same summary as the card, as JSON; 400 if the key is missing and 404 if no student matches.
 */
@RestResource(urlMapping='/campusbridge/student/*')
global with sharing class StudentSummaryApi {

    @HttpGet
    global static void getSummary() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');
        String key = EncodingUtil.urlDecode(req.requestURI.substringAfterLast('/'), 'UTF-8');
        if (String.isBlank(key) || key == 'student') {
            res.statusCode = 400;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, String>{'error' => 'Give a PRN or a Contact Id: /campusbridge/student/<PRN>'}));
            return;
        }
        Id contactId = null;
        if (key.length() >= 15 && key.startsWith('003')) {
            contactId = (Id) key;
        } else {
            List<Contact> found = [SELECT Id FROM Contact WHERE Personal_registration_no__c = :key LIMIT 1];
            if (!found.isEmpty()) { contactId = found[0].Id; }
        }
        StudentSummaryService.Summary s = contactId == null ? null : StudentSummaryService.forContact(contactId);
        if (s == null) {
            res.statusCode = 404;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, String>{'error' => 'No student found for ' + key}));
            return;
        }
        res.statusCode = 200;
        res.responseBody = Blob.valueOf(JSON.serialize(s));
    }
}