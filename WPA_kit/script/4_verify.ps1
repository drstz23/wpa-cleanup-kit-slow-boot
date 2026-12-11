# 4 - VERIFY after the WinRE cleanup (read only).
param([switch]$Assistant)
. "$PSScriptRoot\common.ps1"
Start-Log 'verify'
$pc = @{}; if (Test-Path (Join-Path $Data 'pc.txt')) { Get-Content (Join-Path $Data 'pc.txt') | ForEach-Object { $k, $v = $_ -split '=', 2; $pc[$k] = $v } }

Write-Title 'Result'
$w = Get-WpaInfo
# $pc['KEYS'], not $pc.KEYS: on a hashtable .KEYS is its list of keys
$before = if ($pc['KEYS']) { $pc['KEYS'] } else { '?' }
Write-Log ("WPA keys with the GUID: before {0}, now {1}" -f $before, $w.WithGuid) $(if ($w.WithGuid -lt 1000) { 'Green' } else { 'Red' })
$d = Get-BootDelay
# 10 s: a clean PC measures 0; a few thousand keys already give tens of seconds
$fast = ($null -eq $d.Delay) -or $d.Delay -lt 10
if ($d) { Write-Log (Format-Boot $d) $(if ($null -eq $d.Delay) { 'Gray' } elseif ($fast) { 'Green' } else { 'Yellow' }) }
$wl = Join-Path $Rep 'winre_log.txt'
$last = if (Test-Path $wl) { (Get-Content $wl | Select-String 'RESULT=' | Where-Object { $_.Line -notmatch '^MODE=TEST' } | Select-Object -Last 1).Line }
Write-Log ("Last real run of clean.cmd: " + $(if ($last) { $last } else { 'none found' }))

Write-Title 'Licenses'
$lics = @(Get-Licenses)
$licOk = if ($lics) { $true } else { $null }
foreach ($l in $lics) {
  if ($l.Name -match '^Windows' -and $l.State -ne 'licensed') { $licOk = $false }
  Write-Log ("{0} | {1} | {2}" -f $l.Name, $l.Channel, $l.State) $(if ($l.State -eq 'licensed') { 'Green' } else { 'Yellow' }) }
# a Windows without any product key is not listed at all: that is "not activated", not "all fine"
if ($lics -and -not ($lics | Where-Object { $_.Name -match '^Windows' })) { $licOk = $false; Write-Log 'Windows: NO product key installed' 'Yellow' }
if (-not $lics) { Write-Log 'The licenses could not be read (the licensing service was not ready). Run Verify again in a minute.' 'Yellow' }
elseif (-not $licOk) { Write-Log 'Windows is not activated: Settings -> System -> Activation -> Change product key (a genuine key).' 'Yellow' }

Write-Title 'KMS'
$from = if ($pc['DATE']) { [datetime]$pc['DATE'] } else { (Get-Date).AddDays(-1) }
$ev = @(Get-KmsEvents $from)
Write-Log ("KMS requests {0}: {1}" -f $(if ($pc['DATE']) { "since the backup ($($from.ToString('yyyy-MM-dd HH:mm')))" } else { 'in the last 24 hours (no backup found)' }), $ev.Count) $(if ($ev) { 'Red' } else { 'Green' })
$kr = @(Find-KmsRegistry); Write-Log "KMS servers in the registry: $($kr.Count)" $(if ($kr) { 'Red' } else { 'Green' })

Write-Title 'What next'
if ($w.WithGuid -ge 1000) { $st = 'failed'; $msg = 'Still many keys: the WinRE cleanup was not done or did not succeed.' }
elseif ($ev -or $kr) { $st = 'warn'; $msg = 'KMS requests are still happening: something keeps creating keys. Run the analysis again.' }
elseif ($null -eq $licOk) { $st = 'warn'; $msg = 'Keys are fine, but the licenses could not be read: run Verify again in a minute.' }
elseif (-not $fast) { $st = 'warn'; $msg = 'Keys removed, but the boot is still slow: the delay may have another cause.' }
else { $st = 'done'; $msg = 'All good. Run this check again in a few days: the keys must stay few. Then do the final cleanup.' }
Write-Log $msg $(if ($st -eq 'done') { 'Green' } elseif ($st -eq 'warn') { 'Yellow' } else { 'Red' })
Write-Log "Report saved to: $script:LogFile" 'DarkGray'
$bootTxt = if ($null -ne $d.Delay) { "WPA delay at start $($d.Delay) s" } else { 'WPA delay not measured' }
Set-StepResult 'verify' $st ("keys {0} -> {1}, {2}, Windows {3}, KMS requests {4}" -f $before, $w.WithGuid, $bootTxt, $(if ($null -eq $licOk) { 'unknown' } elseif ($licOk) { 'activated' } else { 'NOT activated' }), $ev.Count) @{
  wpaKeys = $w.WithGuid; bootSeconds = $(if ($null -ne $d.Delay) { $d.Delay } else { -1 }); windowsActivated = $licOk; kmsAfter = $ev.Count; next = $msg }
Exit-Step -Assistant:$Assistant
