$dir = "D:\cbdeploy\campusbridge-lwc\force-app\main\default\classes"

# 1. Give the proven portal class a method that reads one offer by Id
$pp = Join-Path $dir "PortalOfferAction.cls"
$t = [System.IO.File]::ReadAllText($pp)
if ($t.Contains("readOffer(")) { Write-Host "PortalOfferAction already has readOffer" -ForegroundColor Yellow }
else {
  $method = @'

    /** Reads one offer by Id (used by the accept / decline logic). Runs without sharing, like the lookup above. */
    public static Admission_Offer__c readOffer(Id offerId) {
        List<Admission_Offer__c> r = [SELECT Id, Status__c, Accept_By__c, Accepted_At__c, Enroll_By__c, Application__c FROM Admission_Offer__c WHERE Id = :offerId LIMIT 1];
        return r.isEmpty() ? null : r[0];
    }
}
'@
  $i = $t.LastIndexOf("}")
  $t = $t.Substring(0, $i).TrimEnd() + "`r`n" + $method
  [System.IO.File]::WriteAllText($pp, $t)
  Write-Host "Patched PortalOfferAction" -ForegroundColor Green
}

# 2. lockOffer uses it
$ap = Join-Path $dir "AdmissionService.cls"
$a = [System.IO.File]::ReadAllText($ap)
$pat = 'List<Admission_Offer__c> offerRows = \[SELECT[^\]]*\];\s*if \(offerRows\.isEmpty\(\)\) \{ throw new AdmissionException\(''This offer could not be read \(id '' \+ offerId \+ ''\)\.''\); \}\s*return offerRows\[0\];'
$rep = "Admission_Offer__c viaPortal = PortalOfferAction.readOffer(offerId);`r`n        if (viaPortal == null) { throw new AdmissionException('This offer could not be read even by the portal reader (id ' + offerId + ').'); }`r`n        return viaPortal;"
if ([regex]::IsMatch($a, $pat)) {
  $a = [regex]::Replace($a, $pat, { param($m) $rep })
  [System.IO.File]::WriteAllText($ap, $a)
  Write-Host "Patched lockOffer" -ForegroundColor Green
} else { Write-Host "NOT FOUND: lockOffer text" -ForegroundColor Red }

cd D:\cbdeploy\campusbridge-lwc
sf project deploy start -o campusbridge -m ApexClass:PortalOfferAction -m ApexClass:AdmissionService
sf apex run test -o campusbridge -n AcceptAsApplicantDiag -r human -w 10