cd D:\cbdeploy\campusbridge-lwc

# 1. Build and deploy one extra permission set with everything the portal flows need
if (-not (Test-Path .\gen_portal_extras.js)) { Write-Host "Copy gen_portal_extras.js into D:\cbdeploy\campusbridge-lwc first" -ForegroundColor Red; return }
node gen_portal_extras.js
sf project deploy start -o campusbridge -m PermissionSet:CB_Portal_Extras

# 2. Give the demo users the right roles
sf apex run -o campusbridge -f .\portal_roles.apex | Select-String "SETS FOUND|USER:|ADD |REMOVED|DONE|Error|Compile"