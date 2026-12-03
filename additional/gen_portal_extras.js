// Generates the 11 CampusBridge permission sets as metadata XML.
// Usage (from the project folder that holds force-app): node gen_permsets.js
// Needs the objects + classes retrieved first (sf project retrieve start -m CustomObject -m ApexClass -o campusbridge).
const fs = require('fs');
const path = require('path');

const root = path.join('force-app', 'main', 'default');
const objDir = path.join(root, 'objects');
const clsDir = path.join(root, 'classes');
if (!fs.existsSync(objDir)) { console.error('No ' + objDir + ' - run the retrieve first.'); process.exit(1); }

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

const PS = 'CB_Portal_Extras';
const objectSpec = 'Event_Registration__c:E,Exam_Registration__c:E,Student_Charge__c:E,Payment__c:E,Payment_Allocation__c:R,Fee_Schedule__c:R,Notification_Work__c:E,University_Event__c:R,Exam_Sitting__c:R,Program_Change_Request__c:E,Program_Intake__c:R,Program_Enrollment__c:R,Semester_Enrollment__c:R,Course_Registration__c:R,Course_Offering__c:R,Course__c:R,Curriculum_Item__c:R,Result_Attempt__c:R,Coursework_Mark__c:R,Admission_Offer__c:E,Application__c:E,Admission_Pool__c:R,Curriculum_Version__c:R,Program__c:R,Campus__c:R,Department__c:R,Academic_Term__c:R,Staff_Assignment__c:R,Class_Session__c:R,Attendance_Record__c:R,Scholarship_Award__c:R';
const classList = ['StudentCoursesPortal', 'PortalStatusAction', 'PortalOfferAction', 'PortalActions', 'PortalClaimAction', 'StudentSummaryPortal', 'StudentSummaryController', 'EventActions', 'EventCancelAction', 'TransferSubmitAction', 'ExamActions', 'ExamWithdrawAction', 'AdmissionActions', 'AdmissionRespondAction'];

const levels = {};
for (const part of objectSpec.split(',')) { const [k, lvl] = part.trim().split(':'); levels[k] = lvl; }
let xml = '<?xml version="1.0" encoding="UTF-8"?>\n<PermissionSet xmlns="http://soap.sforce.com/2006/04/metadata">\n';
xml += '    <description>Extra object, field and class access that portal users (applicants and students) need for the CampusBridge flows.</description>\n    <hasActivationRequired>false</hasActivationRequired>\n    <label>CB Portal Extras</label>\n';
for (const c of classList.sort()) {
  if (!haveClass.has(c)) { console.warn('skip class (not retrieved): ' + c); continue; }
  xml += '    <classAccesses>\n        <apexClass>' + c + '</apexClass>\n        <enabled>true</enabled>\n    </classAccesses>\n';
}
const objects = Object.keys(levels).sort();
for (const o of objects) {
  if (!fieldsOf[o]) { console.warn('skip object (not retrieved): ' + o); continue; }
  const lvl = levels[o];
  for (const f of fieldsOf[o].sort((a, b) => a.api.localeCompare(b.api))) {
    const edit = CAN_EDIT.includes(lvl) && !f.readOnly;
    xml += '    <fieldPermissions>\n        <editable>' + edit + '</editable>\n        <field>' + o + '.' + f.api + '</field>\n        <readable>true</readable>\n    </fieldPermissions>\n';
  }
}
for (const o of objects) {
  if (!fieldsOf[o]) continue;
  const lvl = levels[o];
  xml += '    <objectPermissions>\n        <allowCreate>' + CAN_CREATE.includes(lvl) + '</allowCreate>\n        <allowDelete>false</allowDelete>\n        <allowEdit>' + CAN_EDIT.includes(lvl) + '</allowEdit>\n        <allowRead>true</allowRead>\n        <modifyAllRecords>false</modifyAllRecords>\n        <object>' + o + '</object>\n        <viewAllRecords>false</viewAllRecords>\n    </objectPermissions>\n';
}
xml += '    <userPermissions>\n        <enabled>true</enabled>\n        <name>RunFlow</name>\n    </userPermissions>\n</PermissionSet>\n';
const outDir = path.join(root, 'permissionsets');
fs.mkdirSync(outDir, { recursive: true });
fs.writeFileSync(path.join(outDir, PS + '.permissionset-meta.xml'), xml);
console.log('wrote ' + PS + ' (' + objects.length + ' objects, ' + classList.length + ' classes)');
