param([Parameter(Mandatory=$true)][string]$ProjectPath)
$ErrorActionPreference = 'Stop'
$base = Split-Path -Parent $MyInvocation.MyCommand.Path
$src = Join-Path $base 'force-app\main\default\dashboards'
$dst = Join-Path $ProjectPath 'force-app\main\default\dashboards'
if (-not (Test-Path (Join-Path $ProjectPath 'sfdx-project.json'))) {
  throw "Not a Salesforce project: $ProjectPath"
}
New-Item -ItemType Directory -Path $dst -Force | Out-Null
$files = Get-ChildItem $src -File -Recurse
foreach ($f in $files) {
  $relative = $f.FullName.Substring($src.Length).TrimStart('\')
  $to = Join-Path $dst $relative
  if (Test-Path $to) { Write-Host "SKIP existing: $relative"; continue }
  New-Item -ItemType Directory -Path (Split-Path $to -Parent) -Force | Out-Null
  Copy-Item $f.FullName $to
  Write-Host "COPIED: $relative"
}
Write-Host 'Copy complete; no deployment performed.'
