$p = "D:\cbdeploy\campusbridge-lwc\force-app\main\default\flows\CB_Register_For_Event.flow-meta.xml"
if (-not (Test-Path $p)) { Write-Host "NOT FOUND: $p" -ForegroundColor Red; return }
$t = [System.IO.File]::ReadAllText($p)
if ($t.Contains("<name>ParticipantId</name>")) { Write-Host "Already patched" -ForegroundColor Yellow; return }

$pat = '(<name>contactId</name>\s*<value>\s*<elementReference>)recordId(</elementReference>)'
if (-not [regex]::IsMatch($t, $pat)) { Write-Host "NOT FOUND: the contactId mapping" -ForegroundColor Red; return }
$t = [regex]::Replace($t, $pat, { param($m) $m.Groups[1].Value + 'ParticipantId' + $m.Groups[2].Value })

$formula = @'
    <formulas>
        <name>ParticipantId</name>
        <dataType>String</dataType>
        <expression>IF(ISBLANK({!$User.ContactId}), {!recordId}, {!$User.ContactId})</expression>
    </formulas>
'@
$i = $t.LastIndexOf("</Flow>")
$t = $t.Substring(0, $i) + $formula + "</Flow>`r`n"
[System.IO.File]::WriteAllText($p, $t)
Write-Host "Patched CB_Register_For_Event" -ForegroundColor Green

cd D:\cbdeploy\campusbridge-lwc
sf project deploy start -o campusbridge -m Flow:CB_Register_For_Event