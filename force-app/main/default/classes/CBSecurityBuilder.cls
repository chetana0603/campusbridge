/**
 * CBSecurityBuilder - builds (or rebuilds) the CampusBridge permission sets in one go.
 * 1. One permission set per persona: Registrar, Dean, HOD, Faculty, Admissions, Exam Controller, Finance, Event Coordinator, Support, Student, Applicant.
 * 2. Each set gets object access by level (R read, C create, E edit, A delete, V view all, W modify all) and field access for every custom field on those objects.
 * 3. Each set also gets the Apex classes behind its buttons (flows call them), and the Run Flows permission.
 * 4. It is safe to run again: it clears the object, field and class access of these sets and writes them fresh. Other settings in an existing set are kept.
 * 5. One persona is built per background job (a chain), so the DML limits are never hit. Start it with: CBSecurityBuilder.run();
 */
public with sharing class CBSecurityBuilder implements Queueable {

    private static final List<String> ORDER = new List<String>{'CB_Registrar', 'CB_Dean', 'CB_HOD', 'CB_Faculty', 'CB_Admissions',
        'CB_Exam_Controller', 'CB_Finance', 'CB_Event_Coordinator', 'CB_Support', 'CB_Student', 'CB_Applicant'};

    private static final List<String> ALL_CLASSES = new List<String>{'AdmissionActions', 'AdmissionRespondAction', 'EnrollmentCompleteAction',
        'RosterFinalizeAction', 'SemesterStartAction', 'ExamActions', 'ExamWithdrawAction', 'ResultOpenMarkingAction', 'ResultPublishAction',
        'PaymentRecordAction', 'EventActions', 'EventCancelAction', 'TransferSubmitAction', 'TransferDecideAction', 'AttendanceActions',
        'AttendanceMarkAction', 'AttendanceTakeAction', 'ScholarshipRunAction', 'StudentSummaryController', 'StudentSummaryApi'};

    private static final Set<String> CAN_CREATE = new Set<String>{'C', 'E', 'A', 'W'};
    private static final Set<String> CAN_EDIT = new Set<String>{'E', 'A', 'W'};
    private static final Set<String> CAN_DELETE = new Set<String>{'A', 'W'};
    private static final Set<String> CAN_VIEW_ALL = new Set<String>{'V', 'W'};

    private Integer idx;
    public CBSecurityBuilder(Integer idx) { this.idx = idx; }

    public static void run() { System.enqueueJob(new CBSecurityBuilder(0)); }

    /** Starts the chain at a later persona (0 = Registrar, 1 = Dean, 2 = HOD, 3 = Faculty, 4 = Admissions, 5 = Exam Controller, 6 = Finance, 7 = Event Coordinator, 8 = Support, 9 = Student, 10 = Applicant). */
    public static void runFrom(Integer start) { System.enqueueJob(new CBSecurityBuilder(start)); }

    public void execute(QueueableContext qc) {
        try {
            build(ORDER[idx]);
        } catch (Exception e) {
            System.debug('CBSEC3 ' + ORDER[idx] + ' failed: ' + e.getMessage());   // one bad persona never stops the others
        }
        if (idx + 1 < ORDER.size()) { System.enqueueJob(new CBSecurityBuilder(idx + 1)); }
    }

    /** Object access per persona. Later entries override earlier ones; '*' means every CampusBridge object. */
    private static Map<String, String> objectSpecs() {
        String academic = 'Academic_Term__c:R,Campus__c:R,Department__c:R,Program__c:R,Curriculum_Version__c:R,Curriculum_Item__c:R,Course__c:R,Course_Offering__c:R,'
            + 'Course_Registration__c:R,Semester_Enrollment__c:R,Program_Enrollment__c:R,Program_Intake__c:R,Room__c:R,Assessment__c:R,Class_Session__c:R,Attendance_Record__c:R,Contact:R';
        return new Map<String, String>{
            'CB_Registrar' => '*:W,Contact:W,Account:W,Case:W',
            'CB_Dean' => '*:R,University_Event__c:E,Contact:R',
            'CB_HOD' => '*:R,Course_Offering__c:E,Staff_Assignment__c:E,Program_Change_Request__c:E,Contact:R',
            'CB_Faculty' => academic + ',Exam_Sitting__c:R,Exam_Registration__c:R,Staff_Assignment__c:R,Class_Session__c:E,Attendance_Record__c:E,Result_Attempt__c:E,Coursework_Mark__c:E',
            'CB_Admissions' => 'Application__c:E,Admission_Pool__c:E,Admission_Offer__c:E,Program_Intake__c:E,Program_Enrollment__c:R,Curriculum_Version__c:R,Program__c:R,'
                + 'Department__c:R,Campus__c:R,Academic_Term__c:R,Fee_Schedule__c:R,Student_Charge__c:R,Contact:E',
            'CB_Exam_Controller' => academic + ',Exam_Sitting__c:A,Exam_Registration__c:E,Result_Attempt__c:E,Coursework_Mark__c:R',
            'CB_Finance' => 'Student_Charge__c:A,Payment__c:A,Payment_Allocation__c:A,Fee_Schedule__c:A,Scholarship_Award__c:R,Scholarship_Run__c:R,Program_Enrollment__c:R,'
                + 'Semester_Enrollment__c:R,Program_Intake__c:R,Academic_Term__c:R,Curriculum_Version__c:R,Admission_Offer__c:R,Application__c:R,University_Event__c:R,Event_Registration__c:R,Contact:R',
            'CB_Event_Coordinator' => 'University_Event__c:E,Event_Registration__c:E,Student_Charge__c:R,Contact:R',
            'CB_Support' => 'Program_Enrollment__c:R,Semester_Enrollment__c:R,Course_Registration__c:R,Result_Attempt__c:R,Exam_Registration__c:R,Student_Charge__c:R,'
                + 'Event_Registration__c:R,Application__c:R,Attendance_Record__c:R,Scholarship_Award__c:R,Contact:E,Case:A,Account:R',
            'CB_Student' => 'Program_Enrollment__c:R,Semester_Enrollment__c:R,Course_Registration__c:R,Course_Offering__c:R,Course__c:R,Academic_Term__c:R,Exam_Sitting__c:R,'
                + 'Exam_Registration__c:R,Result_Attempt__c:R,Student_Charge__c:R,Payment__c:C,Event_Registration__c:R,University_Event__c:R,Program_Change_Request__c:C,'
                + 'Program_Intake__c:R,Scholarship_Award__c:R,Attendance_Record__c:R,Class_Session__c:R,Contact:R',
            'CB_Applicant' => 'Application__c:E,Admission_Offer__c:R,Admission_Pool__c:R,Program_Intake__c:R,Program__c:R,Curriculum_Version__c:R,Student_Charge__c:R,Contact:R'
        };
    }

    /** Apex classes (the buttons' entry points) per persona; '*' means all of them. */
    private static Map<String, String> classSpecs() {
        return new Map<String, String>{
            'CB_Registrar' => '*',
            'CB_Dean' => 'StudentSummaryController',
            'CB_HOD' => 'TransferSubmitAction,TransferDecideAction,AttendanceActions,StudentSummaryController',
            'CB_Faculty' => 'AttendanceActions,AttendanceMarkAction,AttendanceTakeAction,StudentSummaryController',
            'CB_Admissions' => 'AdmissionActions,AdmissionRespondAction,EnrollmentCompleteAction,RosterFinalizeAction',
            'CB_Exam_Controller' => 'SemesterStartAction,ExamActions,ExamWithdrawAction,ResultOpenMarkingAction,ResultPublishAction,StudentSummaryController',
            'CB_Finance' => 'PaymentRecordAction,ScholarshipRunAction,StudentSummaryController',
            'CB_Event_Coordinator' => 'EventActions,EventCancelAction',
            'CB_Support' => 'StudentSummaryController,StudentSummaryApi',
            'CB_Student' => 'ExamActions,ExamWithdrawAction,EventActions,EventCancelAction,TransferSubmitAction,StudentSummaryController',
            'CB_Applicant' => 'AdmissionActions,AdmissionRespondAction'
        };
    }

    public static String build(String apiName) {
        String spec = objectSpecs().get(apiName);
        List<PermissionSet> found = [SELECT Id FROM PermissionSet WHERE Name = :apiName LIMIT 1];
        PermissionSet ps;
        if (found.isEmpty()) {
            ps = new PermissionSet(Name = apiName, Label = apiName.replace('_', ' '), Description = 'CampusBridge persona permission set.');
            ps.PermissionsRunFlow = true;
            insert ps;
        } else {
            ps = found[0];
            ps.PermissionsRunFlow = true;
            update ps;
        }
        // start clean: fields first, then objects, then class access
        delete [SELECT Id FROM FieldPermissions WHERE ParentId = :ps.Id];
        delete [SELECT Id FROM ObjectPermissions WHERE ParentId = :ps.Id];
        delete [SELECT Id FROM SetupEntityAccess WHERE ParentId = :ps.Id AND SetupEntityType = 'ApexClass'];

        Map<String, Schema.SObjectType> g = Schema.getGlobalDescribe();
        List<String> customNames = new List<String>();
        for (String n : g.keySet()) { if (n.endsWith('__c')) { customNames.add(n); } }

        Map<String, String> levels = new Map<String, String>();                 // lower-case object name -> level
        for (String part : spec.split(',')) {
            List<String> kv = part.trim().split(':');
            if (kv[0] == '*') { for (String n : customNames) { levels.put(n, kv[1]); } }
            else { levels.put(kv[0].toLowerCase(), kv[1]); }
        }

        List<ObjectPermissions> ops = new List<ObjectPermissions>();
        List<String> opApi = new List<String>();
        List<String> opLevel = new List<String>();
        for (String lower : levels.keySet()) {
            Schema.SObjectType t = g.get(lower);
            if (t == null) { continue; }
            String api = t.getDescribe().getName();
            String lvl = levels.get(lower);
            ops.add(new ObjectPermissions(ParentId = ps.Id, SobjectType = api, PermissionsRead = true,
                PermissionsCreate = CAN_CREATE.contains(lvl), PermissionsEdit = CAN_EDIT.contains(lvl), PermissionsDelete = CAN_DELETE.contains(lvl),
                PermissionsViewAllRecords = CAN_VIEW_ALL.contains(lvl), PermissionsModifyAllRecords = lvl == 'W'));
            opApi.add(api);
            opLevel.add(lvl);
        }
        List<String> errors = new List<String>();
        List<Database.SaveResult> opRes = Database.insert(ops, false);
        List<FieldPermissions> fps = new List<FieldPermissions>();
        Integer objectsOk = 0;
        for (Integer i = 0; i < opRes.size(); i++) {
            if (!opRes[i].isSuccess()) { errors.add(opApi[i] + ': ' + opRes[i].getErrors()[0].getMessage()); continue; }
            objectsOk++;
            Boolean editable = CAN_EDIT.contains(opLevel[i]);
            for (Schema.SObjectField f : g.get(opApi[i].toLowerCase()).getDescribe().fields.getMap().values()) {
                Schema.DescribeFieldResult fd = f.getDescribe();
                if (!fd.isCustom() || !fd.isPermissionable()) { continue; }
                fps.add(new FieldPermissions(ParentId = ps.Id, SobjectType = opApi[i], Field = opApi[i] + '.' + fd.getName(), PermissionsRead = true,
                    PermissionsEdit = editable && fd.isUpdateable() && !fd.isCalculated() && !fd.isAutoNumber()));
            }
        }
        Integer fieldsOk = 0;
        List<Database.SaveResult> fpRes = Database.insert(fps, false);
        for (Integer i = 0; i < fpRes.size(); i++) {
            if (fpRes[i].isSuccess()) { fieldsOk++; } else if (errors.size() < 5) { errors.add(fps[i].Field + ': ' + fpRes[i].getErrors()[0].getMessage()); }
        }

        Set<String> wanted = new Set<String>();
        String cs = classSpecs().get(apiName);
        if (cs == '*') { wanted.addAll(ALL_CLASSES); } else { for (String c : cs.split(',')) { wanted.add(c.trim()); } }
        List<SetupEntityAccess> sea = new List<SetupEntityAccess>();
        for (ApexClass c : [SELECT Id FROM ApexClass WHERE Name IN :wanted AND NamespacePrefix = null]) { sea.add(new SetupEntityAccess(ParentId = ps.Id, SetupEntityId = c.Id)); }
        List<Database.SaveResult> seaRes = Database.insert(sea, false);
        Integer classesOk = 0;
        for (Database.SaveResult r : seaRes) { if (r.isSuccess()) { classesOk++; } }

        String summary = 'Built: ' + objectsOk + '/' + ops.size() + ' objects, ' + fieldsOk + ' fields, ' + classesOk + '/' + wanted.size() + ' classes, '
            + errors.size() + ' error(s)' + (errors.isEmpty() ? '' : ' - ' + errors[0]);
        try { update new PermissionSet(Id = ps.Id, Description = summary.left(255)); }
        catch (Exception e) { System.debug('CBSEC3 summary not saved for ' + apiName + ': ' + e.getMessage()); }   // the summary is cosmetic
        return summary;
    }
}