$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$utf8 = [System.Text.UTF8Encoding]::new($false)
$files = @(
  'force-app/main/default/permissionsets/CB_Applicant.permissionset-meta.xml',
  'force-app/main/default/classes/CBAssignPortalPermissions.cls',
  'force-app/main/default/classes/CBAssignPortalPermissions.cls-meta.xml'
)
foreach ($relative in $files) {
  $source = Join-Path $PSScriptRoot $relative
  $dest = Join-Path $root $relative
  if (!(Test-Path $source)) { throw "Missing patch file: $source" }
  if (Test-Path $dest) { Copy-Item $dest "$dest.cb-backup" -Force }
  New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
  $content = [System.IO.File]::ReadAllText($source).TrimStart([char]0xFEFF)
  [System.IO.File]::WriteAllText($dest, $content, $utf8)
  Write-Host "Updated $relative"
}
Write-Host 'Files staged. Now run dry-run then deploy commands from README.'
