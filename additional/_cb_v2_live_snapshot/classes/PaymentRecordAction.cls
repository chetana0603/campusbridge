/** PaymentRecordAction - the button behind "CB Record Payment" on a Student Charge. Problems come back as a plain message. */
public with sharing class PaymentRecordAction {
    public class Req {
        @InvocableVariable(label='Charge Id' required=true) public Id chargeId;
        @InvocableVariable(label='Amount (blank = full balance)') public Decimal amount;
        @InvocableVariable(label='Method') public String method;
        @InvocableVariable(label='Receipt Reference') public String receipt;
    }
    public class Res {
        @InvocableVariable(label='Message') public String message;
        @InvocableVariable(label='Success') public Boolean success;
    }

    @InvocableMethod(label='CB Record Payment' description='Records a payment against a charge and completes enrollment when an admission fee is paid')
    public static List<Res> run(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            Res x = new Res();
            try { x.message = FinanceService.recordPayment(r.chargeId, r.amount, r.method, r.receipt); x.success = true; }
            catch (FinanceService.FinanceException e) { x.message = e.getMessage(); x.success = false; }
            out.add(x);
        }
        return out;
    }
}