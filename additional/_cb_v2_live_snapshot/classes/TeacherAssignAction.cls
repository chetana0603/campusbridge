/** TeacherAssignAction - the HOD's "CB Assign Teacher" button on a Course Offering. */
public with sharing class TeacherAssignAction {
    public class Req {
        @InvocableVariable(label='Course Offering Id' required=true) public Id offeringId;
        @InvocableVariable(label='Teacher (User Id)' required=true) public Id teacherId;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Assign Teacher' description='Gives a Faculty user to a course section')
    public static List<Res> run(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try { x.message = TeacherAssignService.assign(r.offeringId, r.teacherId); x.success = true; }
            catch (AttendanceService.AttendanceException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}