param(
    [string]$OrgAlias = 'campusbridge'
)
$ErrorActionPreference = 'Stop'
$specPath = Join-Path $PSScriptRoot 'report_specs.json'
$specs = Get-Content $specPath -Raw | ConvertFrom-Json
$failed = $false
$byObject = $specs | Group-Object obj
foreach ($g in $byObject) {
    $obj = $g.Name
    Write-Host "Checking $obj in org $OrgAlias ..."
    $raw = & sf sobject describe --sobject $obj --target-org $OrgAlias --json
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Could not describe $obj. Verify the object exists and is accessible."
        $failed = $true
        continue
    }
    $description = ($raw -join "`n") | ConvertFrom-Json
    $available = @($description.result.fields | ForEach-Object { $_.name })
    foreach ($spec in $g.Group) {
        $expected = @($spec.fields) + @($spec.grouping)
        foreach ($filter in $spec.filters) { $expected += $filter[0] }
        foreach ($field in ($expected | Sort-Object -Unique)) {
            if ($field -notin $available) {
                Write-Warning "MISSING $obj.$field (used by $($spec.api))"
                $failed = $true
            }
        }
    }
}
if ($failed) {
    Write-Warning 'At least one object/field check failed. Do NOT deploy the affected reports without correcting their XML.'
    exit 1
}
Write-Host 'All referenced underlying sObject fields exist. This does NOT validate report-type availability or report field identifiers; deploy --dry-run next.'
