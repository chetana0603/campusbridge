$dir = "D:\cbdeploy\campusbridge-lwc\force-app\main\default\classes"

function Fix($file, $label, $pattern, $replacement) {
  $p = Join-Path $dir $file
  $t = [System.IO.File]::ReadAllText($p)
  if ([regex]::IsMatch($t, $pattern)) {
    $t = [regex]::Replace($t, $pattern, { param($m) $replacement })
    [System.IO.File]::WriteAllText($p, $t)
    Write-Host "Patched $label" -ForegroundColor Green
  } else { Write-Host "NOT FOUND: $label" -ForegroundColor Red }
}

# 1. lockOffer: plain list query, clear message if unreadable
Fix "AdmissionService.cls" "lockOffer" 'return \[SELECT Id, Status__c, Accept_By__c, Accepted_At__c, Enroll_By__c, Application__c\s+FROM Admission_Offer__c WHERE Id = :offerId FOR UPDATE\];' `
"List<Admission_Offer__c> offerRows = [SELECT Id, Status__c, Accept_By__c, Accepted_At__c, Enroll_By__c, Application__c FROM Admission_Offer__c WHERE Id = :offerId LIMIT 1];
        if (offerRows.isEmpty()) { throw new AdmissionException('This offer could not be read (id ' + offerId + ').'); }
        return offerRows[0];"

# 2. applicant lookup in accept()
Fix "AdmissionService.cls" "accept: applicant row" 'Application__c a = \[SELECT Applicant__r\.Email, Applicant__r\.FirstName FROM Application__c WHERE Id = :o\.Application__c\];' `
"List<Application__c> appRows = [SELECT Applicant__r.Email, Applicant__r.FirstName FROM Application__c WHERE Id = :o.Application__c LIMIT 1];
        if (appRows.isEmpty()) { throw new AdmissionException('The application for this offer could not be read.'); }
        Application__c a = appRows[0];"

# 3. first tuition charge
Fix "FinanceService.cls" "createOfferCharge: application row" 'Application__c a = \[SELECT Applicant__c, Pool__r\.Program_Intake__r\.Curriculum__c FROM Application__c WHERE Id = :offer\.Application__c\];' `
"List<Application__c> appRows = [SELECT Applicant__c, Pool__r.Program_Intake__r.Curriculum__c FROM Application__c WHERE Id = :offer.Application__c LIMIT 1];
        if (appRows.isEmpty()) { return null; }
        Application__c a = appRows[0];"

cd D:\cbdeploy\campusbridge-lwc
sf project deploy start -o campusbridge -m ApexClass:AdmissionService -m ApexClass:FinanceService
sf apex run test -o campusbridge -n AcceptAsApplicantDiag -r human -w 10