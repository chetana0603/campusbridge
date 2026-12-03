/** AttendanceActions - the button "CB Schedule Class" (on a Course Offering). Problems come back as a plain message. */
public with sharing class AttendanceActions {
    public class Req {
        @InvocableVariable(label='Course Offering Id') public Id offeringId;
        @InvocableVariable(label='Room Id') public Id roomId;
        @InvocableVariable(label='Starts At') public Datetime startsAt;
        @InvocableVariable(label='Ends At') public Datetime endsAt;
        @InvocableVariable(label='Class Session Id') public Id sessionId;
        @InvocableVariable(label='Attendance Record Id') public Id recordId;
        @InvocableVariable(label='Status') public String status;
        @InvocableVariable(label='Reason') public String reason;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Schedule Class' description='Books a room for a course section, with clash checks')
    public static List<Res> schedule(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try { x.message = AttendanceService.schedule(r.offeringId, r.roomId, r.startsAt, r.endsAt); x.success = true; }
            catch (AttendanceService.AttendanceException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}