$dir = "D:\cbdeploy\campusbridge-lwc\force-app\main\default\classes"

function Patch($file, $pairs) {
  $p = Join-Path $dir $file
  $t = [System.IO.File]::ReadAllText($p)
  $ok = $true
  foreach ($pair in $pairs) {
    if (-not $t.Contains($pair[0])) { Write-Host "NOT FOUND in ${file}: $($pair[0].Substring(0,50))..." -ForegroundColor Red; $ok = $false }
  }
  if (-not $ok) { return }
  foreach ($pair in $pairs) { $t = $t.Replace($pair[0], $pair[1]) }
  [System.IO.File]::WriteAllText($p, $t)
  Write-Host "Patched $file" -ForegroundColor Green
}

Patch "AdmissionService.cls" @(
  ,@('for (Application__c a : [SELECT Id, Name, Status__c, Merit_Value__c, Submitted_At__c, Applicant__c, Applicant__r.Email, Applicant__r.FirstName',
     'List<Application__c> rankRows = [SELECT Id, Name, Status__c, Merit_Value__c, Submitted_At__c, Applicant__c, Applicant__r.Email, Applicant__r.FirstName')
  ,@('AND Evidence_Verified__c = true AND Merit_Value__c != null AND Submitted_At__c != null]) {',
     "AND Evidence_Verified__c = true AND Merit_Value__c != null AND Submitted_At__c != null];`r`n        for (Application__c a : rankRows) {")
)

Patch "NotificationService.cls" @(
  ,@('for (Notification_Work__c w : [SELECT Event_Key__c FROM Notification_Work__c WHERE Event_Key__c IN :byKey.keySet()]) {',
     "Set<String> keysToCheck = byKey.keySet();`r`n        List<Notification_Work__c> existingRows = [SELECT Event_Key__c FROM Notification_Work__c WHERE Event_Key__c IN :keysToCheck];`r`n        for (Notification_Work__c w : existingRows) {")
)