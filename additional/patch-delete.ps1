$dir = "D:\cbdeploy\campusbridge-lwc\force-app\main\default\classes"

# 1. New small class that removes the draft claim
$cls = @'
public without sharing class PortalDraftRemover {
    /** Removes a draft payment claim so the real payment can be posted with the same receipt reference. */
    public static void remove(Id paymentId) {
        List<Payment__c> rows = [SELECT Id FROM Payment__c WHERE Id = :paymentId LIMIT 1];
        if (!rows.isEmpty()) { delete rows; }
    }
}
'@
[System.IO.File]::WriteAllText((Join-Path $dir "PortalDraftRemover.cls"), $cls)
$meta = '<?xml version="1.0" encoding="UTF-8"?>' + "`r`n" + '<ApexClass xmlns="http://soap.sforce.com/2006/04/metadata"><apiVersion>62.0</apiVersion><status>Active</status></ApexClass>'
[System.IO.File]::WriteAllText((Join-Path $dir "PortalDraftRemover.cls-meta.xml"), $meta)
Write-Host "Wrote PortalDraftRemover" -ForegroundColor Green

# 2. PortalService uses it instead of deleting directly
$p = Join-Path $dir "PortalService.cls"
$t = [System.IO.File]::ReadAllText($p)
if ($t.Contains("delete c;")) {
  [System.IO.File]::WriteAllText($p, $t.Replace("delete c;", "PortalDraftRemover.remove(c.Id);"))
  Write-Host "Patched PortalService" -ForegroundColor Green
} elseif ($t.Contains("PortalDraftRemover.remove")) {
  Write-Host "PortalService already patched" -ForegroundColor Yellow
} else { Write-Host "NOT FOUND: 'delete c;' in PortalService" -ForegroundColor Red }

cd D:\cbdeploy\campusbridge-lwc
sf project deploy start -o campusbridge -m ApexClass:PortalDraftRemover -m ApexClass:PortalService