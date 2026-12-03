// Generates the 11 CampusBridge permission sets as metadata XML.
// Usage (from the project folder that holds force-app): node gen_permsets.js
// Needs the objects + classes retrieved first (sf project retrieve start -m CustomObject -m ApexClass -o campusbridge).
const fs = require('fs');
const path = require('path');

const root = path.join('force-app', 'main', 'default');
const objDir = path.join(root, 'objects');
const clsDir = path.join(root, 'classes');
if (!fs.existsSync(objDir)) { console.error('No ' + objDir + ' - run the retrieve first.'); process.exit(1); }

const ORDER = ['CB_Registrar', 'CB_Dean', 'CB_HOD', 'CB_Faculty', 'CB_Admissions', 'CB_Exam_Controller', 'CB_Finance', 'CB_Event_Coordinator', 'CB_Support', 'CB_Student', 'CB_Applicant'];
const ALL_CLASSES = ['AdmissionActions', 'AdmissionRespondAction', 'EnrollmentCompleteAction', 'RosterFinalizeAction', 'SemesterStartAction', 'ExamActions', 'ExamWithdrawAction', 'ResultOpenMarkingAction', 'ResultPublishAction', 'PaymentRecordAction', 'EventActions', 'EventCancelAction', 'TransferSubmitAction', 'TransferDecideAction', 'AttendanceActions', 'AttendanceMarkAction', 'AttendanceTakeAction', 'ScholarshipRunAction', 'StudentSummaryController', 'StudentSummaryApi', 'PortalActions', 'PortalClaimAction', 'PortalVerifyAction', 'StudentSummaryPortal', 'SlotAttendanceAction', 'TeacherAssignAction', 'EventApprovalAction', 'EventSweepAction'];

const academic = 'Academic_Term__c:R,Campus__c:R,Department__c:R,Program__c:R,Curriculum_Version__c:R,Curriculum_Item__c:R,Course__c:R,Course_Offering__c:R,Course_Registration__c:R,Semester_Enrollment__c:R,Program_Enrollment__c:R,Program_Intake__c:R,Room__c:R,Assessment__c:R,Class_Session__c:R,Attendance_Record__c:R,Contact:R';
const objectSpecs = {
  CB_Registrar: '*:W,Contact:W,Account:W,Case:W',
  CB_Dean: '*:R,University_Event__c:E,Contact:R',
  CB_HOD: '*:R,Course_Offering__c:E,Staff_Assignment__c:E,Program_Change_Request__c:E,Contact:R',
  CB_Faculty: academic + ',Exam_Sitting__c:R,Exam_Registration__c:R,Staff_Assignment__c:R,Class_Session__c:E,Attendance_Record__c:E,Result_Attempt__c:E,Coursework_Mark__c:E',
  CB_Admissions: 'Application__c:E,Admission_Pool__c:E,Admission_Offer__c:E,Program_Intake__c:E,Program_Enrollment__c:R,Curriculum_Version__c:R,Program__c:R,Department__c:R,Campus__c:R,Academic_Term__c:R,Fee_Schedule__c:R,Student_Charge__c:R,Contact:E',
  CB_Exam_Controller: academic + ',Exam_Sitting__c:A,Exam_Registration__c:E,Result_Attempt__c:E,Coursework_Mark__c:R',
  CB_Finance: 'Student_Charge__c:A,Payment__c:A,Payment_Allocation__c:A,Fee_Schedule__c:A,Scholarship_Award__c:R,Scholarship_Run__c:R,Program_Enrollment__c:R,Semester_Enrollment__c:R,Program_Intake__c:R,Academic_Term__c:R,Curriculum_Version__c:R,Admission_Offer__c:R,Application__c:R,University_Event__c:R,Event_Registration__c:R,Contact:R',
  CB_Event_Coordinator: 'University_Event__c:E,Event_Registration__c:E,Student_Charge__c:R,Contact:R',
  CB_Support: 'Program_Enrollment__c:R,Semester_Enrollment__c:R,Course_Registration__c:R,Result_Attempt__c:R,Exam_Registration__c:R,Student_Charge__c:R,Event_Registration__c:R,Application__c:R,Attendance_Record__c:R,Scholarship_Award__c:R,Contact:E,Case:A,Account:R',
  CB_Student: 'Program_Enrollment__c:R,Semester_Enrollment__c:R,Course_Registration__c:R,Course_Offering__c:R,Course__c:R,Academic_Term__c:R,Exam_Sitting__c:R,Exam_Registration__c:R,Result_Attempt__c:R,Student_Charge__c:R,Payment__c:C,Event_Registration__c:R,University_Event__c:R,Program_Change_Request__c:C,Program_Intake__c:R,Scholarship_Award__c:R,Attendance_Record__c:R,Class_Session__c:R,Contact:R',
  CB_Applicant: 'Application__c:E,Admission_Offer__c:R,Admission_Pool__c:R,Program_Intake__c:R,Program__c:R,Curriculum_Version__c:R,Student_Charge__c:R,Contact:R'
};
const classSpecs = {
  CB_Registrar: '*',
  CB_Dean: 'StudentSummaryController,EventApprovalAction',
  CB_HOD: 'TransferSubmitAction,TransferDecideAction,AttendanceActions,StudentSummaryController,TeacherAssignAction',
  CB_Faculty: 'AttendanceActions,AttendanceMarkAction,AttendanceTakeAction,StudentSummaryController,SlotAttendanceAction',
  CB_Admissions: 'AdmissionActions,AdmissionRespondAction,EnrollmentCompleteAction,RosterFinalizeAction',
  CB_Exam_Controller: 'SemesterStartAction,ExamActions,ExamWithdrawAction,ResultOpenMarkingAction,ResultPublishAction,StudentSummaryController',
  CB_Finance: 'PaymentRecordAction,ScholarshipRunAction,StudentSummaryController,PortalVerifyAction',
  CB_Event_Coordinator: 'EventActions,EventCancelAction,EventApprovalAction,EventSweepAction',
  CB_Support: 'StudentSummaryController,StudentSummaryApi',
  CB_Student: 'ExamActions,ExamWithdrawAction,EventActions,EventCancelAction,TransferSubmitAction,StudentSummaryController,PortalActions,PortalClaimAction,StudentSummaryPortal',
  CB_Applicant: 'AdmissionActions,AdmissionRespondAction,PortalActions,PortalClaimAction'
};

const CAN_CREATE = 'CEAW', CAN_EDIT = 'EAW', CAN_DELETE = 'AW', CAN_VIEW_ALL = 'VW';
const tag = (xml, name) => { const m = xml.match(new RegExp('<' + name + '>([\\s\\S]*?)</' + name + '>')); return m ? m[1].trim() : null; };

// custom objects and their permissionable custom fields
const customObjects = fs.readdirSync(objDir).filter(n => n.endsWith('__c') && fs.statSync(path.join(objDir, n)).isDirectory());
const fieldsOf = {};
for (const o of customObjects) {
  fieldsOf[o] = [];
  const fdir = path.join(objDir, o, 'fields');
  if (!fs.existsSync(fdir)) continue;
  for (const f of fs.readdirSync(fdir).filter(n => n.endsWith('.field-meta.xml'))) {
    const x = fs.readFileSync(path.join(fdir, f), 'utf8');
    const type = tag(x, 'type');
    const required = tag(x, 'required') === 'true';
    if (required || type === 'MasterDetail') continue;                      // always visible, cannot be listed
    const readOnly = ['AutoNumber', 'Summary'].includes(type) || x.includes('<formula>');
    fieldsOf[o].push({ api: f.replace('.field-meta.xml', ''), readOnly });
  }
}
const haveClass = new Set(fs.existsSync(clsDir) ? fs.readdirSync(clsDir).filter(n => n.endsWith('.cls')).map(n => n.replace('.cls', '')) : []);

const outDir = path.join(root, 'permissionsets');
fs.mkdirSync(outDir, { recursive: true });
for (const ps of ORDER) {
  const levels = {};
  for (const part of objectSpecs[ps].split(',')) {
    const [k, lvl] = part.trim().split(':');
    if (k === '*') customObjects.forEach(o => { levels[o] = lvl; }); else levels[k] = lvl;
  }
  let xml = '<?xml version="1.0" encoding="UTF-8"?>\n<PermissionSet xmlns="http://soap.sforce.com/2006/04/metadata">\n';
  xml += '    <description>CampusBridge persona permission set.</description>\n    <hasActivationRequired>false</hasActivationRequired>\n    <label>' + ps.replace(/_/g, ' ') + '</label>\n';
  const classes = classSpecs[ps] === '*' ? ALL_CLASSES : classSpecs[ps].split(',').map(s => s.trim());
  for (const c of classes.sort()) {
    if (!haveClass.has(c)) { console.warn('skip class (not retrieved): ' + c); continue; }
    xml += '    <classAccesses>\n        <apexClass>' + c + '</apexClass>\n        <enabled>true</enabled>\n    </classAccesses>\n';
  }
  const objects = Object.keys(levels).sort();
  for (const o of objects) {
    const isCustom = o.endsWith('__c');
    if (isCustom && !fieldsOf[o]) { console.warn('skip object (not retrieved): ' + o); continue; }
    const lvl = levels[o];
    if (isCustom) {
      for (const f of fieldsOf[o].sort((a, b) => a.api.localeCompare(b.api))) {
        const edit = CAN_EDIT.includes(lvl) && !f.readOnly;
        xml += '    <fieldPermissions>\n        <editable>' + edit + '</editable>\n        <field>' + o + '.' + f.api + '</field>\n        <readable>true</readable>\n    </fieldPermissions>\n';
      }
    }
  }
  for (const o of objects) {
    if (o.endsWith('__c') && !fieldsOf[o]) continue;
    const lvl = levels[o];
    xml += '    <objectPermissions>\n        <allowCreate>' + CAN_CREATE.includes(lvl) + '</allowCreate>\n        <allowDelete>' + CAN_DELETE.includes(lvl) + '</allowDelete>\n        <allowEdit>' + CAN_EDIT.includes(lvl) + '</allowEdit>\n        <allowRead>true</allowRead>\n        <modifyAllRecords>' + (lvl === 'W') + '</modifyAllRecords>\n        <object>' + o + '</object>\n        <viewAllRecords>' + CAN_VIEW_ALL.includes(lvl) + '</viewAllRecords>\n    </objectPermissions>\n';
  }
  xml += '    <userPermissions>\n        <enabled>true</enabled>\n        <name>RunFlow</name>\n    </userPermissions>\n</PermissionSet>\n';
  fs.writeFileSync(path.join(outDir, ps + '.permissionset-meta.xml'), xml);
  console.log('wrote ' + ps + ' (' + objects.length + ' objects, ' + classes.length + ' classes)');
}