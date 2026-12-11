# Shared functions of the WPA Cleanup Kit. Load with: . "$PSScriptRoot\common.ps1"
$ErrorActionPreference = 'Continue'
$Kit     = Split-Path $PSScriptRoot -Parent
$Data    = Join-Path $Kit 'data'
$Bak     = Join-Path $Data 'backup'
$Rep     = Join-Path $Data 'reports'
$StDir   = Join-Path $Data 'state'
$AskFile = Join-Path $Data 'question.json'
New-Item -ItemType Directory -Force $Data, $Bak, $Rep, $StDir | Out-Null
$GUID = '8DEC0AF1-0341-4b93-85CD-72606C2DF94C-'
# typical names of unofficial KMS activators/reloaders (searched in tasks, services, processes)
$KmsPattern = 'kms|autopico|kmspico|aact|r@1n|secoh|sppextcomobj(hook|patcher)|ratiborus|tsforge|ohook|massgrave|mas_aio|kmseldi'

$script:LogFile = $null
function Start-Log($name) {
  $script:LogFile = Join-Path $Rep ('{0}_{1:yyyyMMdd_HHmmss}.txt' -f $name, (Get-Date))
  "== $name  PC=$env:COMPUTERNAME  $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Set-Content $script:LogFile -Encoding UTF8
}
function Write-Log($m, $c = 'Gray') { Write-Host $m -ForegroundColor $c; if ($script:LogFile) { Add-Content $script:LogFile $m -Encoding UTF8 } }
function Write-Title($m) { Write-Log ''; Write-Log "=== $m ===" 'Cyan' }
function Test-Admin { ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }
function Stop-IfNotAdmin { if (-not (Test-Admin)) { Write-Log 'Administrator rights are needed: start KIT.cmd and approve the UAC prompt.' 'Red'; exit 1 } }

# A question in the terminal. The Assistant window shows $ifYes/$ifNo/$advice while it waits.
function Ask($question, $ifYes, $ifNo, $advice) {
  [ordered]@{ question = $question; yes = $ifYes; no = $ifNo; advice = $advice } | ConvertTo-Json | Set-Content $AskFile -Encoding UTF8
  try { $a = Read-Host "$question  [Y/N]" } finally { Remove-Item $AskFile -Force -ErrorAction SilentlyContinue }
  $a -match '^[yY]'
}
function Ask-Text($prompt, $explain) {
  [ordered]@{ question = $prompt; yes = $explain; no = 'Anything else cancels: nothing is deleted.'; advice = '' } | ConvertTo-Json | Set-Content $AskFile -Encoding UTF8
  try { Read-Host $prompt } finally { Remove-Item $AskFile -Force -ErrorAction SilentlyContinue }
}
# Result of a step, read by the Assistant: status = done | warn | failed | skipped
function Set-StepResult($step, $status, $summary, $extra = @{}) {
  $o = [ordered]@{ step = $step; status = $status; summary = $summary; time = (Get-Date -Format 's'); report = $script:LogFile }
  foreach ($k in $extra.Keys) { $o[$k] = $extra[$k] }
  $o | ConvertTo-Json | Set-Content (Join-Path $StDir "$step.json") -Encoding UTF8
}
function Exit-Step { param([switch]$Assistant) if ($Assistant) { Write-Host ''; Read-Host 'Finished. Press Enter to close this window' | Out-Null } }

# --- WPA ---
function Get-WpaInfo {
  $names = @(Get-ChildItem HKLM:\SYSTEM\WPA -Name -ErrorAction SilentlyContinue)
  $conG = @($names | Where-Object { $_.StartsWith($GUID, 'OrdinalIgnoreCase') })
  $fam = $conG | ForEach-Object { if ($_ -match '^(.+-\d+P)-\d+$') { $Matches[1].Substring($GUID.Length) } else { 'other' } } | Group-Object | ForEach-Object { "$($_.Name)=$($_.Count)" }
  [pscustomobject]@{ Total = $names.Count; WithGuid = $conG.Count; Families = ($fam -join ', '); Others = $names.Count - $conG.Count }
}
# duration of the last boot phase: kernel start (Kernel-General 12) -> event log start (6005)
function Get-BootDelay {
  try {
    $k = Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-General'; Id = 12 } -MaxEvents 1 -ErrorAction Stop
    # event 12 carries the real kernel start (StartTime) but is written only after Windows has locked every WPA key:
    # the gap is exactly the WPA delay, after a restart or a power-off alike, and WinRE time is not in it
    $st = ([xml]$k.ToXml()).Event.EventData.Data | Where-Object { $_.Name -eq 'StartTime' } | ForEach-Object { ([datetime]$_.'#text').ToLocalTime() }
    [pscustomobject]@{ Start = $(if ($st) { $st } else { $k.TimeCreated }); Delay = $(if ($st) { [math]::Max(0, [int]($k.TimeCreated - $st).TotalSeconds) }) }
  } catch { $null }
}
function Format-Boot($d) {
  if ($null -eq $d.Delay) { "Last start {0:yyyy-MM-dd HH:mm}: the WPA delay cannot be measured on this Windows." -f $d.Start }
  else { "Last start {0:yyyy-MM-dd HH:mm}: delay caused by the WPA keys {1} min {2} s   (0 = no delay)" -f $d.Start, [math]::Floor($d.Delay / 60), ($d.Delay % 60) }
}
# --- licenses (Windows and Office Click-to-Run both appear in SoftwareLicensingProduct) ---
$LicState = @{ 0 = 'unlicensed'; 1 = 'licensed'; 2 = 'initial grace'; 3 = 'additional grace'; 4 = 'non-genuine grace'; 5 = 'NOTIFICATION (not activated)'; 6 = 'extended grace' }
function Get-Licenses {
  # right after sign-in the licensing service may still be starting and return nothing: retry up to 30 s
  for ($i = 0; $i -lt 6; $i++) {
    $p = @(Get-CimInstance SoftwareLicensingProduct -Filter 'PartialProductKey IS NOT NULL' -ErrorAction SilentlyContinue)
    if ($p.Count) { break }; Start-Sleep 5
  }
  try { $p += @(Get-CimInstance OfficeSoftwareProtectionProduct -Filter 'PartialProductKey IS NOT NULL' -ErrorAction Stop) } catch {}
  $p | ForEach-Object { [pscustomobject]@{
      Name = $_.Name; Channel = ($_.Description -replace '^.*,\s*', ''); State = $LicState[[int]$_.LicenseStatus]
      PartialKey = $_.PartialProductKey; Kms = ($_.KeyManagementServiceMachine, $_.DiscoveredKeyManagementServiceMachineName | Where-Object { $_ }) -join ' / '
      IsKms = ($_.Description -match 'KMSCLIENT'); Obj = $_ } }
}
# --- KMS servers set in the registry ---
function Find-KmsRegistry {
  $roots = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SoftwareProtectionPlatform',
  'HKLM:\SOFTWARE\Microsoft\OfficeSoftwareProtectionPlatform',
  'HKLM:\SOFTWARE\WOW6432Node\Microsoft\OfficeSoftwareProtectionPlatform',
  'Registry::HKEY_USERS\S-1-5-20\Software\Microsoft\Windows NT\CurrentVersion\SoftwareProtectionPlatform'
  foreach ($r in $roots) {
    if (-not (Test-Path $r)) { continue }
    foreach ($k in @(Get-Item $r -ErrorAction SilentlyContinue) + @(Get-ChildItem $r -ErrorAction SilentlyContinue)) {
      foreach ($v in 'KeyManagementServiceName', 'KeyManagementServicePort') {
        $val = $k.GetValue($v); if ($null -ne $val -and "$val" -ne '') { [pscustomobject]@{ Key = $k.Name; Value = $v; Data = "$val" } }
      }
    }
  }
}
# --- activator traces ---
function Find-Tasks {
  Get-ScheduledTask -ErrorAction SilentlyContinue | ForEach-Object {
    $a = ($_.Actions | ForEach-Object { "$($_.Execute) $($_.Arguments)" }) -join ' | '
    if ("$($_.TaskName) $a" -match $KmsPattern) { [pscustomobject]@{ Path = $_.TaskPath; Name = $_.TaskName; Action = $a } }
  }
}
function Find-Services {
  Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object { "$($_.Name) $($_.DisplayName) $($_.PathName)" -match $KmsPattern } |
  ForEach-Object { [pscustomobject]@{ Name = $_.Name; Display = $_.DisplayName; Path = $_.PathName; State = $_.State } }
}
function Find-Processes {
  Get-Process -ErrorAction SilentlyContinue | Where-Object { "$($_.ProcessName) $($_.Path)" -match $KmsPattern } |
  ForEach-Object { [pscustomobject]@{ Name = $_.ProcessName; Id = $_.Id; Path = $_.Path } }
}
function Find-Files {
  $w = $env:windir; $pd = $env:ProgramData; $pf = $env:ProgramFiles; $px = ${env:ProgramFiles(x86)}
  $list = "$w\SECOH-QAD.exe", "$w\SECOH-QAD.dll", "$w\System32\SppExtComObjHook.dll", "$w\System32\SppExtComObjPatcher.dll", "$w\System32\SppExtComObjPatcher.exe",
  "$w\KMSAutoS", "$pd\KMSAutoS", "$pd\KMSAuto", "$w\AAct_Tools", "$pd\AAct_Tools", "$pf\KMSpico", "$px\KMSpico", "$pf\KMSAuto Net", "$px\KMSAuto Net",
  "$pf\Microsoft Office\root\vfs\System\sppcs.dll", "$px\Microsoft Office\root\vfs\System\sppcs.dll", "$pf\Microsoft Office\root\vfs\SystemX86\sppcs.dll"
  $list | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
}
function Find-Ifeo {
  foreach ($exe in 'SppExtComObj.exe', 'sppsvc.exe', 'osppsvc.exe') {
    $k = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$exe"
    if (Test-Path $k) { $p = Get-ItemProperty $k; [pscustomobject]@{ Key = $k; Values = (($p.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' } | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join '; ') } }
  }
}
function Find-Hosts {
  $h = "$env:windir\System32\drivers\etc\hosts"
  if (Test-Path $h) { Get-Content $h | Where-Object { $_ -notmatch '^\s*#' -and $_ -match 'kms|licensing|activation|sls\.microsoft|validation' } }
}
function Find-Defender {
  try { $m = Get-MpPreference -ErrorAction Stop } catch { return }
  foreach ($x in @($m.ExclusionPath) + @($m.ExclusionProcess)) { if ($x -and $x -notmatch '^N/A') { [pscustomobject]@{ Type = 'Exclusion'; Id = $x; Name = $x; Kms = ($x -match $KmsPattern) } } }
  $ids = @($m.ThreatIDDefaultAction_Ids); $act = @($m.ThreatIDDefaultAction_Actions)
  for ($i = 0; $i -lt $ids.Count; $i++) {
    if ($act[$i] -ne 6) { continue }  # 6 = Allow
    $n = try { (Get-MpThreatCatalog -ThreatID $ids[$i] -ErrorAction Stop).ThreatName } catch { '?' }
    [pscustomobject]@{ Type = 'Allowed threat'; Id = $ids[$i]; Name = $n; Kms = ("$n" -match 'kms|pico|aact|secoh|ohook') }
  }
}
function Get-KmsEvents($since) {
  @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'Microsoft-Windows-Security-SPP'; Id = 12288; StartTime = $since } -ErrorAction SilentlyContinue)
}
function Get-BitLockerText {
  $v = try { (New-Object -ComObject Shell.Application).NameSpace("$env:SystemDrive\").Self.ExtendedProperty('System.Volume.BitLockerProtection') } catch { $null }
  switch ($v) { 2 { 'off' } 5 { 'suspended' } $null { 'unknown' } default { "ON (code $v): WinRE will ask for the recovery key (aka.ms/myrecoverykey)" } }
}
