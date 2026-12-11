# WPA Cleanup Assistant: a window next to the terminal that explains each step and question and tracks progress.
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
. "$PSScriptRoot\common.ps1"
Set-Location $env:TEMP; [Environment]::CurrentDirectory = $env:TEMP   # do not keep the kit folder busy (the final cleanup may delete it)
$Script = $PSScriptRoot
$PhaseFile = Join-Path $StDir 'phase.json'
$WinreLog = Join-Path $Rep 'winre_log.txt'
$RunOnceKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'
$KitRel = (Split-Path $Kit -NoQualifier)          # e.g. \WPA_kit

function Read-Json($p) { if (Test-Path $p) { try { Get-Content $p -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null } } }
function St($id) { Read-Json (Join-Path $StDir "$id.json") }
function Save-St($id, $status, $summary) { [ordered]@{ step = $id; status = $status; summary = $summary; time = (Get-Date -Format 's') } | ConvertTo-Json | Set-Content (Join-Path $StDir "$id.json") -Encoding UTF8 }

$Steps = @(
  @{ Id = 'analyze'; Title = 'Analyze'; Script = '1_analyze.ps1'; Time = 'about 1 minute'
     What = 'Counts the WPA registry keys, measures how much the WPA keys delayed the last start, lists Windows/Office licenses and looks for traces of KMS activators (tasks, services, files, registry, Defender allowances). It also checks BitLocker and WinRE.'
     Changes = 'Nothing. Read only.' }
  @{ Id = 'remove'; Title = 'Remove KMS activators'; Script = '2_remove.ps1'; Time = '1-5 minutes'
     What = 'For each group of findings the terminal asks Y/N before touching anything. Registry keys and tasks are saved in data\backup\kms first. This stops new WPA keys from being created.'
     Changes = 'Only what you confirm. A KMS license removed = that product becomes not activated until you enter a genuine key.' }
  @{ Id = 'restart'; Title = 'Restart and re-check'; Kind = 'restart'; Time = '2-5 minutes'
     What = 'A normal restart, so the activator is fully gone. When you sign in again this Assistant reopens by itself (approve the UAC prompt) and runs the analysis again: KMS requests since the restart must be 0.'
     Changes = 'Nothing; the PC restarts. AFTER YOU SIGN IN: within 1-2 minutes a UAC prompt appears by itself. Click Yes, then this Assistant reopens. Missed the UAC prompt? Just double-click KIT.cmd: the Assistant continues where it left off.' }
  @{ Id = 'backup'; Title = 'Backup and dry run'; Script = '3_backup_test.ps1'; Time = '2-4 minutes'
     What = 'Creates a restore point, exports the WPA keys, copies the license store and the whole SYSTEM registry file, then runs the WinRE cleanup on a COPY to prove it works on this PC.'
     Changes = 'Adds a restore point and about 100-300 MB of backups in the kit data folder. The real registry is not touched.' }
  @{ Id = 'winre'; Title = 'Clean in WinRE'; Kind = 'winre'; Time = 'about 10 minutes, you at the PC'
     What = 'The real cleanup. Windows locks these keys while it runs, so they can only be removed from the Windows Recovery Environment. I cannot help inside WinRE: follow the instructions below (take a photo of them first).'
     Changes = 'Removes only the WPA subkeys named 8DEC0AF1-0341-4b93-85CD-72606C2DF94C-...; nothing else. AFTER WinRE AND SIGN-IN: within 1-2 minutes a UAC prompt appears by itself. Click Yes, then this Assistant reopens. Missed the UAC prompt? Just double-click KIT.cmd: the Assistant continues where it left off.' }
  @{ Id = 'verify'; Title = 'Verify'; Script = '4_verify.ps1'; Time = 'a few seconds'
     What = 'Checks that the keys are gone, how much the WPA keys still delay the start, whether Windows is still activated and that no KMS requests happen any more. Runs by itself after WinRE.'
     Changes = 'Nothing. Read only.' }
  @{ Id = 'finalize'; Title = 'Final cleanup'; Script = '5_finalize.ps1'; Time = '1 minute'
     What = 'After a few days without problems: deletes the backups, the SYSTEM copy and the reports (optionally keeping the reports in Documents). Can delete the kit too.'
     Changes = 'Deletes the kit data folder; you must type DELETE. The restore point stays.' }
)

# ---------- window ----------
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 Title="WPA Cleanup Assistant" Width="560" Background="#FFFFFF" FontFamily="Segoe UI" FontSize="14" WindowStartupLocation="Manual">
 <DockPanel>
  <Border DockPanel.Dock="Top" Background="#B8F5D0" Padding="18,14">
   <StackPanel>
    <TextBlock Text="WPA Cleanup Assistant" FontSize="22" FontWeight="Bold" Foreground="#0B3B25"/>
    <TextBlock x:Name="Sub" TextWrapping="Wrap" Foreground="#0B3B25" Margin="0,4,0,0"/>
   </StackPanel>
  </Border>
  <Border DockPanel.Dock="Bottom" BorderBrush="#E3E6E9" BorderThickness="0,1,0,0" Padding="12,8">
   <WrapPanel>
    <Button x:Name="BReports" Content="Open reports folder" Padding="10,6" Margin="0,0,8,0"/>
    <Button x:Name="BGuide" Content="Open the guide" Padding="10,6" Margin="0,0,8,0"/>
    <Button x:Name="BReset" Content="Reset progress" Padding="10,6"/>
   </WrapPanel>
  </Border>
  <ScrollViewer VerticalScrollBarVisibility="Auto">
   <StackPanel Margin="18,12">
    <StackPanel x:Name="List"/>
    <Border Height="1" Background="#E3E6E9" Margin="0,12"/>
    <TextBlock x:Name="DTitle" FontSize="20" FontWeight="Bold" TextWrapping="Wrap"/>
    <TextBlock x:Name="DWhat" TextWrapping="Wrap" Margin="0,8,0,0"/>
    <TextBlock x:Name="DChanges" TextWrapping="Wrap" Margin="0,8,0,0" Foreground="#555B61"/>
    <TextBlock x:Name="DTime" TextWrapping="Wrap" Margin="0,4,0,0" Foreground="#555B61"/>
    <Border x:Name="ResBox" Background="#F4F5F6" CornerRadius="8" Padding="12" Margin="0,12,0,0">
     <TextBlock x:Name="DResult" TextWrapping="Wrap"/>
    </Border>
    <Border x:Name="AskBox" Background="#FFF1C2" CornerRadius="8" Padding="12" Margin="0,12,0,0" Visibility="Collapsed">
     <StackPanel>
      <TextBlock Text="The terminal is asking you:" FontWeight="Bold"/>
      <TextBlock x:Name="AQ" TextWrapping="Wrap" FontSize="16" Margin="0,4,0,8"/>
      <TextBlock x:Name="AY" TextWrapping="Wrap" Margin="0,0,0,6"/>
      <TextBlock x:Name="AN" TextWrapping="Wrap" Margin="0,0,0,6"/>
      <TextBlock x:Name="AA" TextWrapping="Wrap" FontWeight="SemiBold"/>
      <TextBlock Text="Type your answer in the terminal window and press Enter." Foreground="#555B61" Margin="0,8,0,0" TextWrapping="Wrap"/>
     </StackPanel>
    </Border>
    <StackPanel x:Name="WinrePanel" Visibility="Collapsed" Margin="0,12,0,0">
     <TextBlock Text="From here on I cannot help you: take a photo of these instructions now." FontWeight="Bold" Foreground="#9A1C1C" TextWrapping="Wrap"/>
     <TextBox x:Name="WinreText" IsReadOnly="True" TextWrapping="Wrap" FontFamily="Consolas" FontSize="13" Margin="0,8,0,0" Padding="8" Background="#0E0F10" Foreground="#B8F5D0" BorderThickness="0"/>
    </StackPanel>
    <WrapPanel Margin="0,14,0,0">
     <Button x:Name="BRun" Padding="16,10" FontSize="15" FontWeight="Bold" Margin="0,0,8,8" Background="#111214" Foreground="White"/>
     <Button x:Name="BAlt" Padding="12,10" Margin="0,0,8,8"/>
    </WrapPanel>
    <TextBlock x:Name="Busy" Foreground="#1F5FBF" TextWrapping="Wrap" FontWeight="SemiBold"/>
   </StackPanel>
  </ScrollViewer>
 </DockPanel>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$ui = @{}; foreach ($n in 'Sub', 'List', 'DTitle', 'DWhat', 'DChanges', 'DTime', 'ResBox', 'DResult', 'AskBox', 'AQ', 'AY', 'AN', 'AA', 'WinrePanel', 'WinreText', 'BRun', 'BAlt', 'Busy', 'BReports', 'BGuide', 'BReset') { $ui[$n] = $win.FindName($n) }
$wa = [Windows.SystemParameters]::WorkArea
$win.Left = $wa.Right - $win.Width; $win.Top = $wa.Top; $win.Height = $wa.Height
$ui.Sub.Text = "PC $env:COMPUTERNAME  -  kit in $Kit"

$script:Proc = $null; $script:ProcStep = $null; $script:Sel = $null; $script:Stamp = ''

# ---------- logic ----------
function Get-Status($s) {
  if ($script:ProcStep -eq $s.Id) { return 'running' }
  $r = St $s.Id; $a = St 'analyze'; $rm = St 'remove'
  if ($r) { return $r.status }
  if ($s.Id -eq 'remove' -and $a -and -not $a.needsRemoval) { return 'skipped' }
  if ($s.Id -eq 'restart' -and (($a -and -not $a.needsRemoval) -or ($rm -and [int]$rm.changes -eq 0))) { return 'skipped' }
  'todo'
}
function Get-Next { foreach ($s in $Steps) { if ((Get-Status $s) -notin 'done', 'skipped') { return $s } }; $Steps[-1] }
$Icon = @{ done = [char]0x2714; warn = [char]0x26A0; failed = [char]0x2716; skipped = [char]0x2013; running = [char]0x25CF; todo = [char]0x25CB }
$Color = @{ done = '#1E7B45'; warn = '#B7791F'; failed = '#B42318'; skipped = '#8A9096'; running = '#1F5FBF'; todo = '#555B61' }

function Show-List {
  $ui.List.Children.Clear(); $i = 0
  foreach ($s in $Steps) {
    $i++; $st = Get-Status $s; $r = St $s.Id
    $b = New-Object Windows.Controls.Border; $b.Padding = '8,6'; $b.CornerRadius = 6; $b.Cursor = 'Hand'; $b.Tag = $s.Id
    if ($script:Sel -and $script:Sel.Id -eq $s.Id) { $b.Background = '#EEF7F1' }
    $g = New-Object Windows.Controls.DockPanel
    $ic = New-Object Windows.Controls.TextBlock; $ic.Text = $Icon[$st]; $ic.Width = 28; $ic.FontSize = 18; $ic.Foreground = $Color[$st]
    $tx = New-Object Windows.Controls.StackPanel
    $t1 = New-Object Windows.Controls.TextBlock; $t1.Text = "$i. $($s.Title)"; $t1.FontWeight = 'SemiBold'
    $t2 = New-Object Windows.Controls.TextBlock; $t2.TextWrapping = 'Wrap'; $t2.Foreground = '#555B61'; $t2.FontSize = 12.5
    $t2.Text = if ($st -eq 'running') { 'running in the terminal...' } elseif ($st -eq 'skipped' -and -not $r) { 'not needed on this PC' } elseif ($r) { $r.summary } else { '' }
    [void]$tx.Children.Add($t1); if ($t2.Text) { [void]$tx.Children.Add($t2) }
    [Windows.Controls.DockPanel]::SetDock($ic, 'Left'); [void]$g.Children.Add($ic); [void]$g.Children.Add($tx); $b.Child = $g
    $b.Add_MouseLeftButtonUp({ param($o) $script:Sel = $Steps | Where-Object { $_.Id -eq $o.Tag }; Show-All })
    [void]$ui.List.Children.Add($b)
  }
}
function Get-WinreText {
@"
1. Click "Restart into WinRE now" (or: Start > Power > hold Shift and click Restart).
2. Blue screen "Choose an option": Troubleshoot > Advanced options > Command Prompt.
   If asked, pick your account and type its PASSWORD (a PIN does not work).
3. Drive letters change in WinRE. Find the kit by typing:
   for %d in (C D E F G H I J K L) do @if exist %d:$KitRel\clean.cmd echo FOUND on %d:
4. Run it with the letter found, for example:
   C:$KitRel\clean.cmd
5. Wait for the box of asterisks:
   DONE    -> type exit, press Enter, choose Continue.
   ERROR   -> take a photo, type exit, choose Continue.
6. Sign in to Windows: this Assistant reopens by itself
   (approve the UAC prompt) and checks the result.
   Missed the UAC prompt? Just double-click KIT.cmd:
   the Assistant continues where it left off.

If Windows does not start: after 2-3 failed starts choose
Advanced options > Troubleshoot > Advanced options > System Restore
> restore point "Before WPA cleanup".
"@
}
function Show-Detail {
  $s = $script:Sel; $st = Get-Status $s; $r = St $s.Id
  $ui.DTitle.Text = "$($Steps.IndexOf($s) + 1). $($s.Title)"
  $ui.DWhat.Text = $s.What; $ui.DChanges.Text = "Changes: $($s.Changes)"; $ui.DTime.Text = "Time: $($s.Time)"
  $res = if ($r) { "Result ($($r.time)): $($r.summary)" + $(if ($r.next) { "`nNext: $($r.next)" } else { '' }) } elseif ($st -eq 'skipped') { 'Not needed on this PC (no activator was found).' } else { 'Not done yet.' }
  $ui.DResult.Text = $res; $ui.ResBox.Background = @{ done = '#E3F6EA'; warn = '#FFF1C2'; failed = '#FFD6D6' }[$st]; if (-not $ui.ResBox.Background) { $ui.ResBox.Background = '#F4F5F6' }
  $ui.WinrePanel.Visibility = if ($s.Kind -eq 'winre') { 'Visible' } else { 'Collapsed' }
  if ($s.Kind -eq 'winre') { $ui.WinreText.Text = Get-WinreText }
  $ui.BRun.Content = switch ($s.Kind) { 'restart' { 'Restart now' } 'winre' { 'Restart into WinRE now' } default { if ($r) { 'Run this step again' } else { 'Run this step' } } }
  $ui.BAlt.Content = if ($s.Kind -eq 'winre') { 'I will restart myself (Shift + Restart)' } elseif ($st -in 'todo', 'failed', 'warn') { 'Mark as skipped' } else { '' }
  $ui.BAlt.Visibility = if ($ui.BAlt.Content) { 'Visible' } else { 'Collapsed' }
  $busy = [bool]$script:Proc
  # hidden while a step runs: a disabled black button shows unreadable white-on-grey text
  if ($busy) { $ui.BRun.Visibility = 'Collapsed'; $ui.BAlt.Visibility = 'Collapsed' } else { $ui.BRun.Visibility = 'Visible' }
  $ui.Busy.Text = if ($busy) { "Running '$((($Steps | Where-Object Id -eq $script:ProcStep)).Title)' in the black terminal window. Read it, answer there; I explain every question here." } else { '' }
}
function Show-Ask {
  $q = Read-Json $AskFile
  if ($q -and $script:Proc) {
    $ui.AskBox.Visibility = 'Visible'; $ui.AQ.Text = $q.question
    $ui.AY.Text = if ($q.question -match 'DELETE') { "If you type DELETE: $($q.yes)" } else { "If you answer Y: $($q.yes)" }
    $ui.AN.Text = if ($q.question -match 'DELETE') { $q.no } else { "If you answer N: $($q.no)" }
    $ui.AA.Text = if ($q.advice) { "Advice: $($q.advice)" } else { '' }
  } else { $ui.AskBox.Visibility = 'Collapsed' }
}
function Show-All { Show-List; Show-Detail; Show-Ask }

function Start-Step($s) {
  # a terminal closed with X while asking leaves its question behind: never show it for another step
  Remove-Item $AskFile -Force -ErrorAction SilentlyContinue
  $cmdArgs = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$Script\$($s.Script)`" -Assistant"
  $script:Proc = Start-Process conhost.exe -ArgumentList $cmdArgs -PassThru
  $script:ProcStep = $s.Id
  Show-All
}
function Set-Comeback($phase) {
  $lines = if (Test-Path $WinreLog) { @(Get-Content $WinreLog).Count } else { 0 }
  [ordered]@{ phase = $phase; time = (Get-Date -Format 's'); winreLogLines = $lines } | ConvertTo-Json | Set-Content $PhaseFile -Encoding UTF8
  New-Item $RunOnceKey -Force -ErrorAction SilentlyContinue | Out-Null
  Set-ItemProperty $RunOnceKey -Name 'WPACleanupAssistant' -Value "`"$Kit\KIT.cmd`""
}
function Invoke-Run {
  $s = $script:Sel
  switch ($s.Kind) {
    'restart' {
      # many WPA keys = the restart itself is slow (several minutes on the loading circle)
      $a = St 'analyze'; $slow = if ($a -and [int]$a.wpaKeys -ge 5000) { "READ THIS FIRST: this PC has $('{0:N0}' -f [int]$a.wpaKeys) WPA keys, so this restart will be SLOW: the PC can stay on the loading circle for several minutes. This is normal: do NOT turn it off and do NOT press the power button. The WinRE step removes this delay.`n`n" } else { '' }
      if ([Windows.MessageBox]::Show("$($slow)The PC will restart in 10 seconds. Save your work first.`n`nAFTER YOU SIGN IN: within 1-2 minutes a UAC prompt appears by itself. Click Yes: this Assistant reopens and runs the analysis again.`n`nMissed the UAC prompt? Just double-click KIT.cmd: the Assistant continues where it left off.", 'Restart', 'OKCancel', 'Information') -ne 'OK') { return }
      Set-Comeback 'restart'; & shutdown.exe /r /t 10 /c 'WPA Cleanup Kit: restart and re-check'; $win.Close()
    }
    'winre' {
      if ([Windows.MessageBox]::Show("Did you take a photo of the instructions?`n`nThe PC will restart directly into the Windows Recovery Environment in 10 seconds. Save your work first.`n`nAFTER WinRE AND SIGN-IN: within 1-2 minutes a UAC prompt appears by itself. Click Yes: this Assistant reopens and checks the result.`n`nMissed the UAC prompt? Just double-click KIT.cmd: the Assistant continues where it left off.", 'Restart into WinRE', 'OKCancel', 'Warning') -ne 'OK') { return }
      Set-Comeback 'winre'
      $o = & reagentc.exe /boottore 2>&1
      if ($LASTEXITCODE -ne 0) { [void][Windows.MessageBox]::Show("Windows could not set the restart into WinRE:`n$o`n`nUse Start > Power > hold Shift and click Restart instead.", 'WinRE'); return }
      & shutdown.exe /r /t 10 /c 'WPA Cleanup Kit: restarting into WinRE'; $win.Close()
    }
    default { Start-Step $s }
  }
}
function Invoke-Alt {
  $s = $script:Sel
  if ($s.Kind -eq 'winre') {
    Set-Comeback 'winre'
    [void][Windows.MessageBox]::Show("OK. When you are ready: Start > Power > hold Shift and click Restart, then follow the instructions.`nAfter WinRE, sign in and approve the UAC prompt: this Assistant reopens by itself.", 'WinRE')
  } else { Save-St $s.Id 'skipped' 'skipped by you'; $script:Sel = Get-Next; Show-All }
}
# coming back after a restart
function Resume-Phase {
  $p = Read-Json $PhaseFile; if (-not $p) { return }
  Remove-Item $PhaseFile -Force -ErrorAction SilentlyContinue
  Remove-ItemProperty $RunOnceKey -Name 'WPACleanupAssistant' -ErrorAction SilentlyContinue
  if ($p.phase -eq 'restart') { Save-St 'restart' 'done' "restarted at $((Get-Date).ToString('HH:mm'))"; $script:Sel = $Steps[0]; Start-Step $Steps[0]; return }
  if ($p.phase -eq 'winre') {
    $new = if (Test-Path $WinreLog) { @(Get-Content $WinreLog | Select-Object -Skip ([int]$p.winreLogLines)) } else { @() }
    $line = ($new | Where-Object { $_ -match 'RESULT=' -and $_ -notmatch '^MODE=TEST' } | Select-Object -Last 1)
    $keys = (Get-WpaInfo).WithGuid
    if ($line -match 'RESULT=(DONE|NOTHING)' -or $keys -lt 1000) { Save-St 'winre' 'done' ("cleanup in WinRE: " + $(if ($line) { ($line -replace '.*BEFORE=(\S+).*', '$1 keys removed') } else { "keys now $keys" })) ; $script:Sel = $Steps[5]; Start-Step $Steps[5] }
    elseif ($line) { Save-St 'winre' 'failed' "clean.cmd reported an error: $line"; $script:Sel = $Steps[4] }
    else { Save-St 'winre' 'warn' "no cleanup run found in the log; WPA still has $keys keys. Go to WinRE again."; $script:Sel = $Steps[4] }
  }
}

# ---------- events ----------
$ui.BRun.Add_Click({ Invoke-Run })
$ui.BAlt.Add_Click({ Invoke-Alt })
$ui.BReports.Add_Click({ Start-Process explorer.exe $Rep })
$ui.BGuide.Add_Click({ $g = Join-Path $Kit 'GUIDE.html'; if (Test-Path $g) { Start-Process $g } })
$ui.BReset.Add_Click({
    if ([Windows.MessageBox]::Show('Forget the progress flags (reports and backups stay)?', 'Reset', 'YesNo') -eq 'Yes') { Get-ChildItem $StDir -Filter *.json | Remove-Item -Force; $script:Sel = $Steps[0]; Show-All } })
$timer = New-Object Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromMilliseconds(700)
$timer.Add_Tick({
    try {
      if ($script:Proc -and $script:Proc.HasExited) {
        $code = $script:Proc.ExitCode; $script:Proc = $null; $done = $script:ProcStep; $script:ProcStep = $null
        Remove-Item $AskFile -Force -ErrorAction SilentlyContinue
        if ($done -eq 'finalize' -and -not (Test-Path $Data)) {
          [void][Windows.MessageBox]::Show('Final cleanup done. The Assistant will close now.', 'Done'); $win.Close(); return }
        New-Item -ItemType Directory -Force $StDir | Out-Null
        $script:Sel = Get-Next; Show-All; $win.Activate() | Out-Null; return
      }
      $stamp = ((Get-ChildItem $StDir -File -ErrorAction SilentlyContinue | ForEach-Object { $_.LastWriteTime.Ticks }) -join ',') + '|' + (Test-Path $AskFile)
      if ($stamp -ne $script:Stamp) { $script:Stamp = $stamp; Show-All }
    } catch { }
  })

$script:Sel = Get-Next
$win.Add_ContentRendered({ Resume-Phase; Show-All; $timer.Start() })
try { [void]$win.ShowDialog() }
catch { "$(Get-Date)  $_" | Add-Content (Join-Path $Rep 'assistant_error.txt'); [void][Windows.MessageBox]::Show("The Assistant stopped: $_", 'Error') }
