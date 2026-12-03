// What the student dashboard will have to show. Run as admin. Read SEED| lines.
for (Program_Enrollment__c pe : [SELECT Student__r.Name, SRN__c, CGPA__c, Student__r.Personal_registration_no__c FROM Program_Enrollment__c ORDER BY Student__r.Name]) {
    Id cid = pe.Student__c;
    Integer regs = [SELECT COUNT() FROM Course_Registration__c WHERE Semester_Enrollment__r.Program_Enrollment__r.Student__c = :cid];
    Integer pub = [SELECT COUNT() FROM Course_Registration__c WHERE Semester_Enrollment__r.Program_Enrollment__r.Student__c = :cid AND Current_Result__r.Status__c = 'Published'];
    Integer att = [SELECT COUNT() FROM Attendance_Record__c WHERE Registration__r.Semester_Enrollment__r.Program_Enrollment__r.Student__c = :cid];
    Integer exams = [SELECT COUNT() FROM Exam_Registration__c WHERE Registration__r.Semester_Enrollment__r.Program_Enrollment__r.Student__c = :cid];
    Integer evts = [SELECT COUNT() FROM Event_Registration__c WHERE Participant__c = :cid];
    Integer chg = [SELECT COUNT() FROM Student_Charge__c WHERE Student__c = :cid];
    System.debug('SEED|' + pe.Student__r.Name + ' SRN=' + pe.SRN__c + ' PRN=' + pe.Student__r.Personal_registration_no__c + ' CGPA=' + pe.CGPA__c
        + ' | courses=' + regs + ' published=' + pub + ' attendance=' + att + ' exams=' + exams + ' events=' + evts + ' charges=' + chg);
}
System.debug('SEED|done');
