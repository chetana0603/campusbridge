/**
 * CaseRouting - sends each student query to the right team and sets its deadline.
 * 1. The case Type decides the queue: Fees -> Finance Desk; Exam and Result -> Exam Cell; Admission -> Admissions Desk; Attendance and Other -> Academic Office.
 * 2. The deadline (Due At) comes from Priority: High 4 hours, Medium 24 hours, Low 72 hours; it is only set when empty.
 * 3. A case that points at a result attempt and has no Type is treated as a Result query.
 * 4. If a queue does not exist yet, the case simply stays with its creator, so nothing ever fails; changing the Type later re-routes an open case.
 * 5. CaseEscalationBatch (hourly) escalates open cases past their deadline.
 */
public with sharing class CaseRouting {

    @TestVisible static final Map<String, String> QUEUE_BY_TYPE = new Map<String, String>{
        'Fees' => 'Finance_Desk', 'Exam' => 'Exam_Cell', 'Result' => 'Exam_Cell',
        'Admission' => 'Admissions_Desk', 'Attendance' => 'Academic_Office', 'Other' => 'Academic_Office'};

    public static void beforeInsert(List<Case> cases) {
        route(cases, null);
    }

    public static void beforeUpdate(List<Case> cases, Map<Id, Case> oldMap) {
        route(cases, oldMap);
    }

    private static void route(List<Case> cases, Map<Id, Case> oldMap) {
        Map<String, Id> queues = new Map<String, Id>();
        for (Group g : [SELECT Id, DeveloperName FROM Group WHERE Type = 'Queue' AND DeveloperName IN :new Set<String>(QUEUE_BY_TYPE.values())]) {
            queues.put(g.DeveloperName, g.Id);
        }
        for (Case c : cases) {
            if (c.Type == null && c.Result_Attempt__c != null) { c.Type = 'Result'; }
            Boolean typeChanged = oldMap == null || oldMap.get(c.Id).Type != c.Type;
            if (typeChanged && c.Status != 'Closed' && c.Type != null && QUEUE_BY_TYPE.containsKey(c.Type)) {
                Id q = queues.get(QUEUE_BY_TYPE.get(c.Type));
                if (q != null) { c.OwnerId = q; }
            }
            if (oldMap == null && c.Due_At__c == null) {
                Integer hours = c.Priority == 'High' ? 4 : (c.Priority == 'Low' ? 72 : 24);
                c.Due_At__c = System.now().addHours(hours);
            }
        }
    }
}