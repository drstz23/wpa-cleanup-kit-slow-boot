# 3 - BACKUP AND DRY RUN. Restore point, WPA export, license store copy, full SYSTEM copy, then clean.cmd on a copy.
param([switch]$Assistant)
. "$PSScriptRoot\common.ps1"
Stop-IfNotAdmin
Start-Log 'backup_test'
function Finish($status, $sum, $extra = @{}) { Set-StepResult 'backup' $status $sum $extra; Write-Log "Report saved to: $script:LogFile" 'DarkGray'; Exit-Step -Assistant:$Assistant; exit }

$w = Get-WpaInfo
Write-Log ("WPA keys with the GUID: {0} ({1})" -f $w.WithGuid, $w.Families) 'White'
if ($w.WithGuid -lt 5000 -and -not (Ask 'There are few keys: the cleanup is probably not needed. Continue anyway?' 'Backups and the dry run are made anyway (useful as a test).' 'Stops here; nothing is changed.' 'N, unless you are testing the kit.')) { Finish 'skipped' 'Stopped: few keys' }
$traces = @(Find-Tasks) + @(Find-Services) + @(Find-Files) + @(Find-Ifeo) + @(Find-KmsRegistry)
if ($traces.Count -and -not (Ask "There are still $($traces.Count) KMS/activator findings. Continue anyway?" 'Backups are made, but after the cleanup the activator will create new keys.' 'Stops here: go back to step 2 (Remove KMS activators).' 'N')) { Finish 'skipped' 'Stopped: activator still present' }
$freeGB = (Get-PSDrive ($Kit.Substring(0, 1))).Free / 1GB
if ($freeGB -lt 1) { Write-Log "Not enough space on the kit drive: $([math]::Round($freeGB,1)) GB" 'Red'; Finish 'failed' 'Not enough disk space' }

Write-Title 'Restore point'
$rpText = 'none'
try {
  $n0 = @(Get-ComputerRestorePoint -ErrorAction Stop).Count
  Checkpoint-Computer -Description 'Before WPA cleanup' -RestorePointType MODIFY_SETTINGS -WarningAction SilentlyContinue -ErrorAction Stop
  if (@(Get-ComputerRestorePoint).Count -eq $n0) {
    # Windows creates at most one restore point every 24 hours: lift the limit just for this one
    $sr = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
    New-ItemProperty $sr -Name SystemRestorePointCreationFrequency -Value 0 -PropertyType DWord -Force | Out-Null
    Checkpoint-Computer -Description 'Before WPA cleanup' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
    Remove-ItemProperty $sr -Name SystemRestorePointCreationFrequency -ErrorAction SilentlyContinue
  }
  $rp = Get-ComputerRestorePoint | Sort-Object SequenceNumber | Select-Object -Last 1
  $rpText = "#{0} '{1}' {2}" -f $rp.SequenceNumber, $rp.Description, $rp.ConvertToDateTime($rp.CreationTime); Write-Log "Created: $rpText" 'Green'
} catch {
  Write-Log "Restore point NOT created: $_" 'Red'
  if (Ask "System protection may be off. Turn it on for $env:SystemDrive and retry?" "System Restore is enabled on $env:SystemDrive (it uses a few % of the disk) and the restore point is created." 'Next question: continue without a restore point or stop.' 'Y') {
    Enable-ComputerRestore -Drive "$env:SystemDrive\"; Checkpoint-Computer -Description 'Before WPA cleanup' -RestorePointType MODIFY_SETTINGS
    $rp = Get-ComputerRestorePoint | Sort-Object SequenceNumber | Select-Object -Last 1; $rpText = "#$($rp.SequenceNumber)"; Write-Log "Created: $rpText" 'Green'
  } elseif (-not (Ask 'Continue WITHOUT a restore point?' 'Only the file backups remain as a way back. Not recommended.' 'Stops here; nothing is changed.' 'N')) { Finish 'failed' 'Stopped: no restore point' }
}

Write-Title 'License store and WPA'
Stop-Service sppsvc -Force -ErrorAction SilentlyContinue; Start-Sleep 2
& robocopy.exe "$env:windir\System32\spp\store" (Join-Path $Bak 'spp_store') /E /B /COPY:DAT /R:1 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null
$rc = $LASTEXITCODE; $nf = @(Get-ChildItem (Join-Path $Bak 'spp_store') -Recurse -File -Force -ErrorAction SilentlyContinue).Count
Write-Log "License store copied: $nf files (robocopy code $rc)" $(if ($rc -lt 8 -and $nf -gt 0) { 'Green' } else { 'Red' })
$exp = Join-Path $Bak 'WPA_export.reg'
& reg.exe export HKLM\SYSTEM\WPA $exp /y 2>&1 | Out-Null
$lines = @(Select-String -Path $exp -Pattern '^\[HKEY_LOCAL_MACHINE\\SYSTEM\\WPA\\').Count
Write-Log ("WPA export: {0} keys, {1:N1} MB" -f $lines, ((Get-Item $exp).Length / 1MB)) $(if ($lines -ge $w.WithGuid) { 'Green' } else { 'Red' })
$hiv = Join-Path $Bak 'SYSTEM_copy.hiv'; if (Test-Path $hiv) { Remove-Item $hiv -Force }
& reg.exe save HKLM\SYSTEM $hiv /y 2>&1 | Out-Null
Write-Log ("Full SYSTEM copy: {0:N1} MB" -f ((Get-Item $hiv).Length / 1MB)) 'Green'
# pc.txt: clean.cmd reads it in WinRE to check the disk belongs to this PC (ASCII only)
"PC=$env:COMPUTERNAME`r`nDATE=$(Get-Date -Format 'yyyy-MM-dd HH:mm')`r`nKEYS=$($w.WithGuid)" | Set-Content (Join-Path $Data 'pc.txt') -Encoding ASCII

Write-Title 'Dry run of clean.cmd on a copy'
& cmd.exe /c "`"$Kit\clean.cmd`" TEST"
$res = (Get-Content (Join-Path $Rep 'winre_log.txt') | Select-String 'RESULT=' | Select-Object -Last 1).Line
Get-ChildItem $Data -File -Force | Where-Object Name -like 'SYSTEM_test.hiv*' | Remove-Item -Force -ErrorAction SilentlyContinue
$ok = $res -match 'RESULT=DONE'
Write-Log "Dry run result: $res" $(if ($ok) { 'Green' } else { 'Red' })

Write-Title 'Next'
Write-Log "BitLocker on $env:SystemDrive : $(Get-BitLockerText)"
if ($ok) { Write-Log 'Everything is ready for the WinRE step.' 'Yellow' } else { Write-Log 'The dry run did NOT succeed: do not go to WinRE.' 'Red' }
Finish $(if ($ok) { 'done' } else { 'failed' }) $(if ($ok) { "Backups made, restore point $rpText, dry run OK" } else { "Dry run failed: $res" }) @{ restorePoint = $rpText; wpaKeys = $w.WithGuid; dryRun = "$res" }
