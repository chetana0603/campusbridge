$p = "D:\cbdeploy\campusbridge-lwc\force-app\main\default\classes\AdmissionRespondAction.cls"
$new = @'
public without sharing class AdmissionRespondAction {
    @InvocableMethod(label='CB Respond To Offer' description='Pass an Admission Offer Id and Decision = Accept or Decline')
    public static List<AdmissionActions.Res> respond(List<AdmissionActions.Req> reqs) {
        List<AdmissionActions.Res> out = new List<AdmissionActions.Res>();
        Id myContact = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId()].ContactId;
        for (AdmissionActions.Req r : reqs) {
            Id offerId = r.recordId;
            if (myContact != null) {
                // Portal applicant: always answer her own open offer, found the same way the Offers page found it
                PortalOfferAction.Res mine = PortalOfferAction.describe(myContact);
                if (!mine.found || mine.offerId == null) { throw new AdmissionService.AdmissionException('You have no open offer to answer.'); }
                offerId = mine.offerId;
            }
            if (r.decision == 'Accept') { AdmissionService.accept(offerId); }
            else if (r.decision == 'Decline') { AdmissionService.decline(offerId); }
            else { throw new AdmissionService.AdmissionException('Decision must be Accept or Decline.'); }
            AdmissionActions.Res x = new AdmissionActions.Res(); x.message = r.decision == 'Accept' ? 'Offer accepted. Please complete enrollment before the deadline in your email.' : 'Offer declined. The seat has been released.'; out.add(x);
        }
        return out;
    }
}
'@
[System.IO.File]::WriteAllText($p, $new)
Write-Host "Rewrote AdmissionRespondAction" -ForegroundColor Greena$dir = "D:\cbdeploy\campusbridge-lwc\force-app\main\default\classes"
foreach ($f in @("AdmissionService.cls","FinanceService.cls","NotificationService.cls")) {
  $p = Join-Path $dir $f
  $t = [System.IO.File]::ReadAllText($p)
  if ($t.Contains("public inherited sharing class")) {
    [System.IO.File]::WriteAllText($p, $t.Replace("public inherited sharing class", "public without sharing class"))
    Write-Host "Patched $f" -ForegroundColor Green
  } elseif ($t.Contains("public with sharing class")) {
    [System.IO.File]::WriteAllText($p, $t.Replace("public with sharing class", "public without sharing class"))
    Write-Host "Patched $f (was with sharing)" -ForegroundColor Green
  } else { Write-Host "Already without sharing or not found: $f" -ForegroundColor Yellow }
}
cd D:\cbdeploy\campusbridge-lwc
sf project deploy start -o campusbridge -m ApexClass:AdmissionService -m ApexClass:FinanceService -m ApexClass:NotificationService -m ApexClass:AdmissionRespondAction