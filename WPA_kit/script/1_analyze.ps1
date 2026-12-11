# 1 - ANALYZE (read only). With administrator rights it also checks Defender and WinRE.
param([switch]$Assistant)
. "$PSScriptRoot\common.ps1"
Start-Log 'analyze'
$adm = Test-Admin
Write-Log "PC: $env:COMPUTERNAME   Windows: $((Get-CimInstance Win32_OperatingSystem).Caption)   Administrator: $adm" 'White'

Write-Title 'WPA registry keys'
$w = Get-WpaInfo
Write-Log ("WPA subkeys: {0}   with the 8DEC0AF1 GUID: {1}   ({2})   others: {3}" -f $w.Total, $w.WithGuid, $w.Families, $w.Others) 'White'
$d = Get-BootDelay
if ($d) { Write-Log (Format-Boot $d) 'White' }
$needsClean = $w.WithGuid -ge 5000
Write-Log $(if ($needsClean) { 'VERDICT: too many keys, the cleanup is recommended.' } else { 'VERDICT: few keys, the cleanup should not be needed.' }) $(if ($needsClean) { 'Yellow' } else { 'Green' })

Write-Title 'Licenses'
$lic = @(Get-Licenses)
foreach ($l in $lic) { Write-Log ("{0} | {1} | {2} | key ...{3}{4}" -f $l.Name, $l.Channel, $l.State, $l.PartialKey, $(if ($l.Kms) { " | KMS server: $($l.Kms)" } else { '' })) $(if ($l.IsKms) { 'Yellow' } else { 'Gray' }) }
if (-not ($lic | Where-Object { $_.Name -match '^Windows' })) { Write-Log 'Windows: NO product key installed, so it is not activated. Enter a genuine key: Settings -> System -> Activation.' 'Yellow' }
$kmsLic = @($lic | Where-Object IsKms)
if ($kmsLic) { Write-Log "WARNING: $($kmsLic.Count) KMS (volume) licenses. Unless this PC belongs to a company with its own KMS server, they come from an unofficial activator." 'Yellow' }
$boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
$ev30 = Get-KmsEvents (Get-Date).AddDays(-30)
$evBoot = @($ev30 | Where-Object { $_.TimeCreated -gt $boot })
Write-Log ("KMS activation requests (SPP event 12288): last 30 days {0}, since the last boot {1}{2}" -f $ev30.Count, $evBoot.Count, $(if ($ev30) { "   latest: $($ev30[0].TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'))" } else { '' })) $(if ($evBoot) { 'Yellow' } else { 'Gray' })

Write-Title 'KMS servers in the registry'
$kr = @(Find-KmsRegistry); if ($kr) { $kr | ForEach-Object { Write-Log "$($_.Key)  $($_.Value)=$($_.Data)" 'Yellow' } } else { Write-Log 'none' 'Green' }

Write-Title 'Activator / reloader traces'
$tr = 0
foreach ($t in @(Find-Tasks))     { $tr++; Write-Log "Scheduled task: $($t.Path)$($t.Name)  ->  $($t.Action)" 'Yellow' }
foreach ($s in @(Find-Services))  { $tr++; Write-Log "Service: $($s.Name) ($($s.State))  ->  $($s.Path)" 'Yellow' }
foreach ($p in @(Find-Processes)) { $tr++; Write-Log "Running process: $($p.Name) [$($p.Id)]  ->  $($p.Path)" 'Yellow' }
foreach ($f in @(Find-Files))     { $tr++; Write-Log "File/folder: $f" 'Yellow' }
foreach ($i in @(Find-Ifeo))      { $tr++; Write-Log "IFEO hook: $($i.Key)  $($i.Values)" 'Yellow' }
foreach ($h in @(Find-Hosts))     { $tr++; Write-Log "hosts file line: $h" 'Yellow' }
if ($adm) {
  foreach ($x in @(Find-Defender)) {
    if ($x.Kms) { $tr++ }
    Write-Log ("Defender - {0}: {1} {2}" -f $x.Type, $x.Name, $(if ($x.Kms) { '<- KMS related' } else { '(not KMS related, left alone)' })) $(if ($x.Kms) { 'Yellow' } else { 'Gray' })
  }
} else { Write-Log 'Defender: needs administrator rights' 'DarkGray' }
if ($tr -eq 0) { Write-Log 'no traces found' 'Green' }

Write-Title 'Ready for WinRE?'
$bl = Get-BitLockerText
Write-Log "BitLocker on $env:SystemDrive : $bl"
$re = 'unknown'
if ($adm) { $line = (& reagentc.exe /info) | Where-Object { $_ -match 'Status|Stato' } | Select-Object -First 1; if ($line) { $re = ($line -split ':', 2)[1].Trim() }; Write-Log "WinRE: $re" }
else { Write-Log 'WinRE: needs administrator rights' 'DarkGray' }
$free = [math]::Round((Get-PSDrive ($Kit.Substring(0, 1))).Free / 1GB, 1)
Write-Log "Free space on the kit drive ($($Kit.Substring(0,2))): $free GB (about 1 GB needed)"

Write-Title 'Summary'
$needsRemoval = ($kmsLic.Count + $kr.Count + $tr + $evBoot.Count) -gt 0
Write-Log ("WPA keys to remove: {0}  |  KMS/activator findings: {1}  |  KMS requests since boot: {2}" -f $w.WithGuid, ($kmsLic.Count + $kr.Count + $tr), $evBoot.Count) 'White'
$next = if ($needsRemoval) { 'Remove the KMS activator first, otherwise the keys grow back.' } elseif ($needsClean) { 'Backup and dry run.' } else { 'Nothing to do on this PC.' }
Write-Log "NEXT: $next" 'Yellow'
Write-Log "Report saved to: $script:LogFile" 'DarkGray'
$sum = "{0} WPA keys, WPA delay at start {1} s, {2} activator findings, {3} KMS requests since boot" -f $w.WithGuid, $(if ($null -ne $d.Delay) { $d.Delay } else { '?' }), ($kmsLic.Count + $kr.Count + $tr), $evBoot.Count
Set-StepResult 'analyze' 'done' $sum @{
  wpaKeys = $w.WithGuid; bootSeconds = $(if ($null -ne $d.Delay) { $d.Delay } else { -1 }); findings = ($kmsLic.Count + $kr.Count + $tr); kmsSinceBoot = $evBoot.Count
  needsRemoval = $needsRemoval; needsClean = $needsClean; bitlocker = $bl; winre = $re; freeGB = $free; next = $next }
Exit-Step -Assistant:$Assistant
