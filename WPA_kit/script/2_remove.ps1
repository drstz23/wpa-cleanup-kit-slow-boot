# 2 - REMOVE KMS ACTIVATORS. Asks for each group; saves what can be restored in data\backup\kms.
param([switch]$Assistant)
. "$PSScriptRoot\common.ps1"
Stop-IfNotAdmin
Start-Log 'remove_kms'
$kb = Join-Path $Bak 'kms'; New-Item -ItemType Directory -Force $kb | Out-Null
function Export-Key($regPath, $name) { & reg.exe export $regPath (Join-Path $kb "$name.reg") /y 2>&1 | Out-Null }
$done = 0

Write-Title 'Processes'
$pr = @(Find-Processes)
if ($pr) { $pr | ForEach-Object { Write-Log "$($_.Name) [$($_.Id)] $($_.Path)" 'Yellow' }
  if (Ask 'Close these processes?' 'The listed activator programs are closed now. Nothing is deleted yet.' 'They keep running; the next questions can still remove their files, but some may be locked.' 'Y') {
    $pr | ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue; Write-Log "closed $($_.Name)"; $done++ } } }
else { Write-Log 'none' 'Green' }

Write-Title 'Scheduled tasks'
$ts = @(Find-Tasks)
if ($ts) { $ts | ForEach-Object { Write-Log "$($_.Path)$($_.Name) -> $($_.Action)" 'Yellow' }
  if (Ask 'Delete these scheduled tasks?' 'Each task is first saved as XML in data\backup\kms, then deleted. These tasks are what re-runs the activator and keeps creating WPA keys.' 'The tasks stay: the activator keeps running and the WPA keys will grow again after the cleanup.' 'Y, unless a task is clearly yours and not related to activation.') {
    foreach ($t in $ts) {
      Export-ScheduledTask -TaskPath $t.Path -TaskName $t.Name | Set-Content (Join-Path $kb ('task_' + ($t.Name -replace '[^\w-]', '_') + '.xml')) -Encoding Unicode
      Unregister-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -Confirm:$false -ErrorAction Continue; Write-Log "deleted $($t.Name)"; $done++ } } }
else { Write-Log 'none' 'Green' }

Write-Title 'Services'
$sv = @(Find-Services)
if ($sv) { $sv | ForEach-Object { Write-Log "$($_.Name) ($($_.State)) -> $($_.Path)" 'Yellow' }
  if (Ask 'Stop and delete these services?' 'Each service registry key is saved first, then the service is stopped and deleted.' 'The services stay and can keep activating via KMS.' 'Y, unless a service is clearly not an activator.') {
    foreach ($s in $sv) { Export-Key "HKLM\SYSTEM\CurrentControlSet\Services\$($s.Name)" "service_$($s.Name)"
      Stop-Service $s.Name -Force -ErrorAction SilentlyContinue; $r = & sc.exe delete $s.Name 2>&1; Write-Log "service $($s.Name): $r"; $done++ } } }
else { Write-Log 'none' 'Green' }

Write-Title 'IFEO hooks on the licensing service'
$if = @(Find-Ifeo)
if ($if) { $if | ForEach-Object { Write-Log "$($_.Key)  $($_.Values)" 'Yellow' }
  if (Ask 'Remove these hooks?' 'The keys are saved first, then removed. Windows does not create these keys itself: they inject the activator into the licensing service.' 'The hook stays and the activator keeps working.' 'Y') {
    foreach ($i in $if) { $n = Split-Path $i.Key -Leaf; Export-Key ($i.Key -replace '^HKLM:', 'HKLM') "ifeo_$n"; Remove-Item $i.Key -Recurse -Force; Write-Log "removed IFEO $n"; $done++ } } }
else { Write-Log 'none' 'Green' }

Write-Title 'Activator files and folders'
$fl = @(Find-Files)
if ($fl) { $fl | ForEach-Object { Write-Log $_ 'Yellow' }
  Write-Log 'These files are NOT backed up: they are unofficial activation programs.' 'DarkGray'
  if (Ask 'Delete them?' 'The listed files and folders are deleted permanently (no copy is kept).' 'They stay on disk and can be run again.' 'Y') {
    foreach ($f in $fl) { Remove-Item -LiteralPath $f -Recurse -Force -ErrorAction Continue; Write-Log "$f -> $(if (Test-Path -LiteralPath $f) { 'NOT deleted' } else { 'deleted' })"; $done++ } } }
else { Write-Log 'none' 'Green' }

Write-Title 'KMS servers in the registry'
$kr = @(Find-KmsRegistry)
if ($kr) { $kr | ForEach-Object { Write-Log "$($_.Key)  $($_.Value)=$($_.Data)" 'Yellow' }
  if (Ask 'Remove these values?' 'The keys are saved first, then only the KMS server name/port values are removed. Windows and Office stop contacting that server.' 'Windows/Office keep trying the KMS server: every failed attempt can create a new WPA key.' 'Y, unless this is a company PC that activates against the company KMS server.') {
    $j = 0; foreach ($k in ($kr | Select-Object -ExpandProperty Key -Unique)) { $j++; Export-Key $k "kms_server_$j" }
    foreach ($k in $kr) { Remove-ItemProperty -Path "Registry::$($k.Key)" -Name $k.Value -ErrorAction Continue; Write-Log "removed $($k.Value) from $($k.Key)"; $done++ } } }
else { Write-Log 'none' 'Green' }

Write-Title 'Installed KMS licenses'
$kl = @(Get-Licenses | Where-Object IsKms)
if ($kl) {
  foreach ($l in $kl) {
    Write-Log "$($l.Name) | $($l.State) | key ...$($l.PartialKey) | server: $($l.Kms)" 'Yellow'
    if (Ask '  Remove this KMS license?' "The KMS product key is uninstalled. '$($l.Name)' becomes NOT activated until you enter a genuine key (Settings -> System -> Activation, or Office -> Account)." 'The KMS key stays and keeps trying to activate: the WPA keys keep growing.' 'Y on a home PC. N on a company PC that activates against the company KMS server.') {
      try { Invoke-CimMethod -InputObject $l.Obj -MethodName UninstallProductKey -ErrorAction Stop | Out-Null; Write-Log '  removed'; $done++ } catch { Write-Log "  ERROR: $_" 'Red' } }
  } }
else { Write-Log 'none' 'Green' }

Write-Title 'Microsoft Defender'
$df = @(Find-Defender | Where-Object Kms)
if ($df) { $df | ForEach-Object { Write-Log "$($_.Type): $($_.Name)" 'Yellow' }
  if (Ask 'Remove these Defender exclusions/allowances?' 'Defender will detect and block the activator again if it reappears. Other exclusions are not touched.' 'Defender keeps ignoring the activator.' 'Y') {
    foreach ($x in $df) {
      if ($x.Type -eq 'Exclusion') { Remove-MpPreference -ExclusionPath $x.Id -ErrorAction SilentlyContinue; Remove-MpPreference -ExclusionProcess $x.Id -ErrorAction SilentlyContinue }
      else { Remove-MpPreference -ThreatIDDefaultAction_Ids $x.Id -ErrorAction Continue }
      Write-Log "removed: $($x.Name)"; $done++ } } }
else { Write-Log 'nothing KMS related (other entries are left alone)' 'Green' }

Write-Title 'End'
Write-Log "Changes made: $done. Backups in $kb" 'White'
if ($done -gt 0 -and (Ask 'Run a Defender quick scan now?' 'Defender scans the usual places for leftovers (a few minutes).' 'No scan now; you can run one later from Windows Security.' 'Y')) { Start-MpScan -ScanType QuickScan; Write-Log 'Quick scan finished.' }
$next = if ($done -gt 0) { 'Restart the PC, then analyze again: KMS requests must be gone.' } else { 'Nothing to remove. Next: backup and dry run.' }
Write-Log "NEXT: $next" 'Yellow'
Write-Log "Report saved to: $script:LogFile" 'DarkGray'
Set-StepResult 'remove' 'done' "$done changes made" @{ changes = $done; next = $next }
Exit-Step -Assistant:$Assistant
