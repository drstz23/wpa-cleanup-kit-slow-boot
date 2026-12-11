# 5 - FINAL CLEANUP: deletes the kit backups, copies and reports; optionally the kit itself.
param([switch]$Assistant)
. "$PSScriptRoot\common.ps1"
Stop-IfNotAdmin
$w = Get-WpaInfo
$mb = [math]::Round(((Get-ChildItem $Data -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum) / 1MB, 1)
Write-Host "Folder to delete: $Data  ($mb MB: WPA export, license store, SYSTEM copy, reports)" -ForegroundColor White
if ($w.WithGuid -ge 1000) { Write-Host "WARNING: WPA still has $($w.WithGuid) keys: the cleanup looks NOT done. The backups are still needed." -ForegroundColor Red }
Write-Host 'The restore point "Before WPA cleanup" stays: Windows removes old restore points by itself.' -ForegroundColor DarkGray
if ((Ask-Text 'To delete, type DELETE' 'Typing DELETE (capital letters) removes the data folder: backups, the SYSTEM copy and the reports. After this there is no way back except the restore point.') -cne 'DELETE') {
  Write-Host 'Cancelled, nothing deleted.'; Exit-Step -Assistant:$Assistant; exit }

if (Ask 'Keep a copy of the reports (a few KB) in Documents\WPA_reports?' 'The text reports are copied to Documents\WPA_reports before deleting.' 'The reports are deleted with everything else.' 'Y: they are tiny and useful if something comes back.') {
  $dst = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WPA_reports'; New-Item -ItemType Directory -Force $dst | Out-Null
  Copy-Item (Join-Path $Rep '*') $dst -Force; Write-Host "Reports copied to $dst" -ForegroundColor Green
}
$delKit = Ask "Delete the kit too ($Kit)?" 'The whole kit folder is deleted a few seconds after this window closes. The Assistant closes too.' 'The kit stays, ready to be used on another PC (its data folder is empty).' 'N if you want to use it on another PC.'
Remove-Item $Data -Recurse -Force -ErrorAction Continue
Write-Host $(if (Test-Path $Data) { "Something was not deleted in $Data" } else { 'Backups and copies deleted.' }) -ForegroundColor $(if (Test-Path $Data) { 'Red' } else { 'Green' })
if ($delKit) {
  # the kit is in use: a separate cmd deletes it after this window and the Assistant have closed
  Start-Process cmd.exe -ArgumentList "/c timeout /t 6 /nobreak >nul & rmdir /s /q `"$Kit`"" -WindowStyle Hidden -WorkingDirectory $env:TEMP
  Write-Host 'The kit will be deleted in a few seconds.' -ForegroundColor Green
  exit 99
}
Exit-Step -Assistant:$Assistant
