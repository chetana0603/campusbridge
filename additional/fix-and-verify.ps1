$dir = "D:\cbdeploy\campusbridge-lwc\force-app\main\default\classes"
foreach ($f in @("AdmissionService.cls","FinanceService.cls","NotificationService.cls")) {
  $p = Join-Path $dir $f
  $t = [System.IO.File]::ReadAllText($p)
  $t = $t.Replace("public inherited sharing class","public without sharing class").Replace("public with sharing class","public without sharing class")
  [System.IO.File]::WriteAllText($p, $t)
  Write-Host ("{0}: {1}" -f $f, ((Select-String -Path $p -Pattern "sharing class").Line.Trim()))
}
cd D:\cbdeploy\campusbridge-lwc
sf project deploy start -o campusbridge -m ApexClass:AdmissionService -m ApexClass:FinanceService -m ApexClass:NotificationService -m ApexClass:AdmissionRespondAction
sf apex run test -o campusbridge -n AcceptAsApplicantDiag -r human -w 10