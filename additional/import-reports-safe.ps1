param(
    [Parameter(Mandatory=$true)][string]$ProjectPath
)
$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'force-app\main\default\reports\CampusBridgeReports'
$dest = Join-Path $ProjectPath 'force-app\main\default\reports\CampusBridgeReports'
if (-not (Test-Path (Join-Path $ProjectPath 'sfdx-project.json'))) {
    throw 'ProjectPath does not contain sfdx-project.json.'
}
if (-not (Test-Path $source)) { throw "Package's source reports directory was not found: $source" }
New-Item -ItemType Directory -Path $dest -Force | Out-Null
$copied = 0
$skipped = 0
Get-ChildItem -Path $source -Filter '*.report-meta.xml' -File | ForEach-Object {
    $destination = Join-Path $dest $_.Name
    if (Test-Path $destination) {
        Write-Host "SKIP existing: $($_.Name)"
        $skipped++
    }
    else {
        Copy-Item -LiteralPath $_.FullName -Destination $destination
        Write-Host "COPIED: $($_.Name)"
        $copied++
    }
}
Write-Host "Copied $copied new report files; skipped $skipped existing files. No deployment performed."
Write-Host 'Your existing CampusBridgeReports.reportFolder-meta.xml was not changed.'
