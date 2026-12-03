/** SlotAttendanceAction - the teacher's "CB Take Slot Attendance" button. Absentees come in as the ticked Course Registration Ids. */
public with sharing class SlotAttendanceAction {
    public class Req {
        @InvocableVariable(label='Course Offering Id' required=true) public Id offeringId;
        @InvocableVariable(label='Class Date' required=true) public Date classDate;
        @InvocableVariable(label='Class Hour (1-8)' required=true) public Integer slotNo;
        @InvocableVariable(label='Absent Course Registration Ids') public List<Id> absentIds;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Take Slot Attendance' description='Takes attendance for one section, date and class hour; ticked students are marked Absent')
    public static List<Res> run(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try { x.message = SlotAttendanceService.takeBySlot(r.offeringId, r.classDate, r.slotNo, r.absentIds); x.success = true; }
            catch (AttendanceService.AttendanceException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}