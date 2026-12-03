/**
 * NotificationService - the one place that sends emails.
 * Business code calls queue(...), which saves a Notification_Work__c row (the "outbox").
 * A Queueable then sends the pending rows. Event_Key__c is unique, so the same event is never
 * emailed twice, and a failed email stays in the outbox with its error for a retry.
 */
public without sharing class NotificationService {

    public class Request {
        public String kind;        // Application, Offer, Enrollment, Hall Ticket, Result, Payment, Scholarship, Event
        public Id sourceId;
        public String recipient;
        public String subject;
        public String body;
        public String eventKey;    // unique per event, e.g. 'OFFER|<applicationId>'
        public Request(String kind, Id sourceId, String recipient, String subject, String body, String eventKey) {
            this.kind = kind; this.sourceId = sourceId; this.recipient = recipient;
            this.subject = subject; this.body = body; this.eventKey = eventKey;
        }
    }

    /** Saves the requests (skipping blanks and ones already saved) and starts the sender. */
    public static void queue(List<Request> requests) {
        Map<String, Request> byKey = new Map<String, Request>();
        for (Request r : requests) {
            if (String.isNotBlank(r.recipient) && String.isNotBlank(r.eventKey)) {
                byKey.put(r.eventKey, r);
            }
        }
        if (byKey.isEmpty()) { return; }
        Set<String> keysToCheck = byKey.keySet();
        // The outbox is an internal queue, not user data: every persona's services write to it, so it
        // is read and written in system mode rather than granted to all eleven permission sets.
        List<Notification_Work__c> existingRows = Database.query(
            'SELECT Event_Key__c FROM Notification_Work__c WHERE Event_Key__c IN :keysToCheck',
            AccessLevel.SYSTEM_MODE);
        for (Notification_Work__c w : existingRows) {
            byKey.remove(w.Event_Key__c);
        }
        List<Notification_Work__c> rows = new List<Notification_Work__c>();
        for (Request r : byKey.values()) {
            rows.add(new Notification_Work__c(
                Kind__c = r.kind, Source_Id__c = r.sourceId,
                Recipient__c = r.recipient, Status__c = 'Pending', Attempts__c = 0, Event_Key__c = r.eventKey,
                Payload__c = JSON.serialize(new Map<String, String>{'subject' => r.subject, 'body' => r.body})));
        }
        if (!rows.isEmpty()) {
            Database.insert(rows, AccessLevel.SYSTEM_MODE);
            dispatch();
        }
    }

    public static void queueOne(Request r) {
        queue(new List<Request>{r});
    }

    /** Starts the sender if there is room in this transaction. Safe to call any time. */
    public static void dispatch() {
        if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new SendJob());
        }
    }

    public class SendJob implements Queueable {
        public void execute(QueueableContext ctx) {
            List<Notification_Work__c> pending = Database.query(
                'SELECT Id, Recipient__c, Payload__c, Attempts__c FROM Notification_Work__c ' +
                'WHERE Status__c = \'Pending\' AND (Attempts__c = null OR Attempts__c < 3) ' +
                'ORDER BY CreatedDate LIMIT 100', AccessLevel.SYSTEM_MODE);
            if (pending.isEmpty()) { return; }
            List<Messaging.SingleEmailMessage> mails = new List<Messaging.SingleEmailMessage>();
            for (Notification_Work__c w : pending) {
                Map<String, Object> p = (Map<String, Object>) JSON.deserializeUntyped(w.Payload__c);
                Messaging.SingleEmailMessage m = new Messaging.SingleEmailMessage();
                m.setToAddresses(new List<String>{w.Recipient__c});
                m.setSubject((String) p.get('subject'));
                m.setPlainTextBody((String) p.get('body'));
                m.setSaveAsActivity(false);
                mails.add(m);
            }
            List<Messaging.SendEmailResult> results = Messaging.sendEmail(mails, false);
            for (Integer i = 0; i < pending.size(); i++) {
                Notification_Work__c w = pending[i];
                w.Attempts__c = (w.Attempts__c == null ? 0 : w.Attempts__c) + 1;
                if (results[i].isSuccess()) {
                    w.Status__c = 'Sent';
                    w.Sent_At__c = System.now();
                    w.Last_Error__c = null;
                } else {
                    w.Last_Error__c = results[i].getErrors()[0].getMessage().left(250);
                    if (w.Attempts__c >= 3) { w.Status__c = 'Failed'; }
                }
            }
            Database.update(pending, AccessLevel.SYSTEM_MODE);
        }
    }
}