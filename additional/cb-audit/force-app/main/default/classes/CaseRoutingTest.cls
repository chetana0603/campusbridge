/** CaseRoutingTest - routing by type, deadlines by priority, re-routing and hourly escalation. */
@IsTest
private class CaseRoutingTest {

    private static Id makeQueue(String devName) {
        Group g = new Group(Name = devName.replace('_', ' '), DeveloperName = devName, Type = 'Queue');
        insert g;
        insert new QueueSobject(QueueId = g.Id, SobjectType = 'Case');
        return g.Id;
    }

    /** Uses the real queues when they exist (they do in your org); creates them only in an org that has none. Setup records are created in their own context to avoid mixed-DML errors. */
    private static Map<String, Id> queues() {
        Map<String, Id> m = new Map<String, Id>();
        for (Group g : [SELECT Id, DeveloperName FROM Group WHERE Type = 'Queue' AND DeveloperName IN ('Finance_Desk', 'Exam_Cell', 'Admissions_Desk', 'Academic_Office')]) {
            m.put(g.DeveloperName, g.Id);
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            for (String n : new List<String>{'Finance_Desk', 'Exam_Cell', 'Admissions_Desk', 'Academic_Office'}) {
                if (!m.containsKey(n)) { m.put(n, makeQueue(n)); }
            }
        }
        return m;
    }

    @IsTest
    static void aFeesCaseGoesToTheFinanceDeskWithADeadline() {
        Map<String, Id> q = queues();
        Case c = new Case(Subject = 'Fee receipt missing', Type = 'Fees', Priority = 'High', Origin = 'Web');
        insert c;
        Case saved = [SELECT OwnerId, Due_At__c FROM Case WHERE Id = :c.Id];
        System.assertEquals(q.get('Finance_Desk'), saved.OwnerId);
        System.assert(saved.Due_At__c > System.now().addHours(3) && saved.Due_At__c < System.now().addHours(5), 'High priority = about 4 hours');
    }

    @IsTest
    static void examAndResultQueriesShareTheExamCell() {
        Map<String, Id> q = queues();
        insert new List<Case>{new Case(Subject = 'Hall ticket', Type = 'Exam'), new Case(Subject = 'Marks query', Type = 'Result')};
        for (Case c : [SELECT OwnerId FROM Case]) { System.assertEquals(q.get('Exam_Cell'), c.OwnerId); }
    }

    @IsTest
    static void aCaseWithoutATypeStaysWithItsCreatorButStillGetsADeadline() {
        Case c = new Case(Subject = 'General question');
        insert c;
        Case saved = [SELECT OwnerId, Due_At__c FROM Case WHERE Id = :c.Id];
        System.assertEquals(UserInfo.getUserId(), saved.OwnerId);
        System.assertNotEquals(null, saved.Due_At__c);
    }

    @IsTest
    static void changingTheTypeReroutesAnOpenCase() {
        Map<String, Id> q = queues();
        Case c = new Case(Subject = 'Wrong desk', Type = 'Fees');
        insert c;
        update new Case(Id = c.Id, Type = 'Attendance');
        System.assertEquals(q.get('Academic_Office'), [SELECT OwnerId FROM Case WHERE Id = :c.Id].OwnerId);
    }

    @IsTest
    static void overdueOpenCasesEscalateAndClosedOnesDoNot() {
        Case late = new Case(Subject = 'Late', Type = 'Other', Status = 'New', Due_At__c = System.now().addHours(-2));
        Case done = new Case(Subject = 'Done', Type = 'Other', Status = 'Closed', Due_At__c = System.now().addHours(-2));
        insert new List<Case>{late, done};
        Test.startTest();
        Database.executeBatch(new CaseEscalationBatch(), 100);
        Test.stopTest();
        Case l = [SELECT Status, SLAViolation__c, Priority FROM Case WHERE Id = :late.Id];
        System.assertEquals('Escalated', l.Status);
        System.assertEquals('Yes', l.SLAViolation__c);
        System.assertEquals('High', l.Priority);
        System.assertEquals('Closed', [SELECT Status FROM Case WHERE Id = :done.Id].Status);
    }
}