/** AttendanceMarkAction - the button "CB Mark Attendance" (on an Attendance Record). */
public with sharing class AttendanceMarkAction {
    @InvocableMethod(label='CB Mark Attendance' description='Changes one attendance record and warns the student if attendance drops under 75%')
    public static List<AttendanceActions.Res> mark(List<AttendanceActions.Req> reqs) {
        List<AttendanceActions.Res> out = new List<AttendanceActions.Res>();
        for (AttendanceActions.Req r : reqs) {
            AttendanceActions.Res x = new AttendanceActions.Res();
            try { x.message = AttendanceService.markStatus(r.recordId, r.status, r.reason); x.success = true; }
            catch (AttendanceService.AttendanceException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}