/** AttendanceTakeAction - the button "CB Take Attendance" (on a Class Session). */
public with sharing class AttendanceTakeAction {
    @InvocableMethod(label='CB Take Attendance' description='Marks all confirmed students Present and closes the class as Held')
    public static List<AttendanceActions.Res> take(List<AttendanceActions.Req> reqs) {
        List<AttendanceActions.Res> out = new List<AttendanceActions.Res>();
        for (AttendanceActions.Req r : reqs) {
            AttendanceActions.Res x = new AttendanceActions.Res();
            try { x.message = AttendanceService.takeAttendance(r.sessionId); x.success = true; }
            catch (AttendanceService.AttendanceException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}