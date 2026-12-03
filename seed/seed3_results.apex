// SEED 3: marks and publishes results (Aditi all pass, Bhavna one backlog, Charan two backlogs). Re-run until ALL DONE.
Map<String, List<Decimal>> cw = new Map<String, List<Decimal>>{
    'Aditi Rao' => new List<Decimal>{36, 34, 38, 35}, 'Bhavna Iyer' => new List<Decimal>{30, 28, 24, 20}, 'Charan Reddy' => new List<Decimal>{22, 18, 15, 12}};
Map<String, List<Decimal>> ex = new Map<String, List<Decimal>>{
    'Aditi Rao' => new List<Decimal>{92, 85, 95, 80}, 'Bhavna Iyer' => new List<Decimal>{75, 65, 50, 30}, 'Charan Reddy' => new List<Decimal>{55, 50, 30, 28}};
List<Exam_Sitting__c> sits = [SELECT Id FROM Exam_Sitting__c WHERE Term__r.Code__c = 'DEMO1' ORDER BY Course__r.Name];
for (Integer i = 0; i < sits.size(); i++) {
    if (Limits.getQueries() > 55) { System.debug('SEED|RUN AGAIN: run seed3 once more'); return; }
    Id sid = sits[i].Id;
    if ([SELECT COUNT() FROM Result_Attempt__c WHERE Exam_Registration__r.Sitting__c = :sid AND Status__c = 'Published'] > 0
        && [SELECT COUNT() FROM Result_Attempt__c WHERE Exam_Registration__r.Sitting__c = :sid AND Status__c = 'Draft'] == 0) { continue; }
    try { ResultService.openMarking(sid); } catch (Exception e) { System.debug('SEED|open ' + i + ': ' + e.getMessage()); }
    List<Result_Attempt__c> ras = [SELECT Id, Exam_Registration__r.Registration__r.Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name
        FROM Result_Attempt__c WHERE Exam_Registration__r.Sitting__c = :sid AND Status__c = 'Draft'];
    for (Result_Attempt__c r : ras) {
        String nm = r.Exam_Registration__r.Registration__r.Semester_Enrollment__r.Program_Enrollment__r.Student__r.Name;
        Integer k = Math.mod(i, 4);
        r.Coursework_Points__c = cw.containsKey(nm) ? cw.get(nm)[k] : 30;
        r.Exam_Raw_Score__c = ex.containsKey(nm) ? ex.get(nm)[k] : 70;
    }
    update ras;
    try { System.debug('SEED|publish ' + i + ': ' + ResultService.publish(sid)); } catch (Exception e) { System.debug('SEED|publish ' + i + ' failed: ' + e.getMessage()); }
}
System.debug('SEED|ALL DONE seed3. Refresh your dashboards.');
