CampusBridge Phase 1 minimal portal access repair

PURPOSE
- CB_Applicant: Application__c Create = true (does NOT grant Edit, Delete, Modify All, or administrative field edits).
- CBAssignPortalPermissions: automatically assigns CB_Applicant only to new portal Users whose Contacts have NO Program_Enrollment__c record, preserving the existing PortalRoleGrant transition to CB_Student.
- Reuse existing trigger. No Flow or controller edits.

HOW TO RUN (PowerShell, inside D:\cbdeploy\campusbridge-lwc)
1. Expand-Archive -Path "<downloaded ZIP path>" -DestinationPath ".\CB_Repair_P1" -Force
2. & ".\CB_Repair_P1\apply_patch.ps1"
3. sf project deploy start -o campusbridge --dry-run --metadata "PermissionSet:CB_Applicant" "ApexClass:CBAssignPortalPermissions"
4. IF dry run succeeds: sf project deploy start -o campusbridge --metadata "PermissionSet:CB_Applicant" "ApexClass:CBAssignPortalPermissions"
5. IF deployment succeeds: sf apex run -o campusbridge --file "scripts/assignExistingPortalUsers.apex"
6. sf data query -o campusbridge -q "SELECT Parent.Name, SobjectType, PermissionsCreate, PermissionsEdit FROM ObjectPermissions WHERE Parent.Name = 'CB_Applicant' AND SobjectType = 'Application__c'"
7. sf data query -o campusbridge -q "SELECT ApexClass.Name, Status, NumberOfErrors, ExtendedStatus FROM AsyncApexJob WHERE ApexClass.Name IN ('CBAssignPortalPermissions','CBAssignPortalAccountAccess') ORDER BY CreatedDate DESC LIMIT 10"
8. Test CB Portal Apply as Rohan, then verify Application__c record.

This patch has been checked against the uploaded metadata, NOT tested in the live Salesforce org. The auto-assignment job may log per-user failures even with Status Completed; validate actual PermissionSetAssignment records.

ROLLBACK
- Pre-existing files are copied to .cb-backup by apply_patch.ps1.
- Restore backed-up files and redeploy BOTH modified metadata components if needed.
