# VIctory Launcher: a window for starting Xbox Series games under VIctory with measured presets, per-switch settings,
# live fps, session logs, reports, and updates built from public source.
# Start it with "Launch VIctory.cmd" (double-click). Windows PowerShell 5.1 and WPF only: nothing to install.
param([switch]$NoUpdateCheck, [string]$Snapshot)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
# The launcher's window is started hidden: an error that stops it would leave nothing on screen. It is shown
# in a box and kept in crash.log beside the settings.
trap {
  $where = "$($_.InvocationInfo.ScriptName | Split-Path -Leaf):$($_.InvocationInfo.ScriptLineNumber)"
  $text = "$($_.Exception.Message)`r`n(at $where)"
  try {
    $dir = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher'; New-Item -ItemType Directory -Force $dir | Out-Null
    Add-Content -LiteralPath (Join-Path $dir 'crash.log') -Value "$(Get-Date -Format s)  $text`r`n$($_.ScriptStackTrace)`r`n"
  } catch {}
  [void][System.Windows.Forms.MessageBox]::Show("The launcher stopped:`r`n`r`n$text`r`n`r`nSend a screenshot of this to Real_Xaros. It is also in %LOCALAPPDATA%\VIctoryLauncher\crash.log. Deleting settings.json in that folder starts the launcher with fresh settings.", 'VIctory Launcher')
  exit 1
}

# A launcher file missing (an update cut short, an antivirus that took one away: a player's launcher stopped at
# start without lib\Agility.ps1) is fetched again from the launcher's repository before anything loads it.
foreach ($f in 'lib/Switches.ps1', 'lib/Config.ps1', 'lib/Engine.ps1', 'lib/Update.ps1', 'lib/System.ps1', 'lib/Agility.ps1', 'lib/Build-Engine.ps1',
               'lib/Setup-PC.ps1', 'lib/Prebuild-Shaders.ps1', 'lib/Uninstall.ps1', 'ui/Main.xaml') {
  $p = Join-Path $PSScriptRoot $f
  if (Test-Path -LiteralPath $p) { continue }
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null
    Invoke-WebRequest -Uri "https://raw.githubusercontent.com/real69xaros/victory-lowend-guide/main/launcher/$f" -OutFile $p -UseBasicParsing `
      -Headers @{ 'User-Agent' = 'VIctoryLauncher' } -TimeoutSec 30
  } catch {}
}
. (Join-Path $PSScriptRoot 'lib\Switches.ps1')
. (Join-Path $PSScriptRoot 'lib\Config.ps1')
. (Join-Path $PSScriptRoot 'lib\Engine.ps1')
. (Join-Path $PSScriptRoot 'lib\Update.ps1')
. (Join-Path $PSScriptRoot 'lib\System.ps1')
# The DirectX 12 runtime helper: without it the launcher still runs (the engine falls back to Windows' own
# runtime); it only cannot fetch the newer one.
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'lib\Agility.ps1')) { . (Join-Path $PSScriptRoot 'lib\Agility.ps1') }
else { function Confirm-Agility([string]$engine) { "helper missing (lib\Agility.ps1): Windows' own DirectX 12 runtime is used" } }

# ---- window -------------------------------------------------------------------------------------------------
$xamlText = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'ui\Main.xaml') -Raw
$window = [Windows.Markup.XamlReader]::Parse($xamlText)
$ui = @{}
foreach ($m in [regex]::Matches($xamlText, 'x:Name="(\w+)"')) { $ui[$m.Groups[1].Value] = $window.FindName($m.Groups[1].Value) }

$cfg = Read-Config
if (-not $Snapshot -and -not (Test-Path -LiteralPath $script:ConfigPath)) { Save-Config $cfg }   # first start: keep the paths found
# A preset other than Custom is taken as it is in this version: new optimizations in an update reach you.
if ($cfg.preset -ne 'Custom' -and $script:Presets.Contains($cfg.preset)) {
  $overrides = $cfg.advanced.overrides; Set-Preset $cfg $cfg.preset; $cfg.advanced.overrides = $overrides
  if (-not $Snapshot) { Save-Config $cfg }
}
# Engines are built without the diagnostics feature from 1.3.9 on: its timers cost ~10 % of the frame
# (walking 120-126 ms vs 133-141 ms, 30 Nov). Once, for launchers that had the old default.
if (-not $cfg.updates.releaseMoved) {
  $cfg.updates.releaseMoved = $true
  if ($cfg.updates.profile -eq 'diag') { $cfg.updates.profile = 'release'; $script:profileMoved = $true }
  if (-not $Snapshot) { Save-Config $cfg }
}
$script:justUpdated = $cfg.ui.lastSeenVersion -and $cfg.ui.lastSeenVersion -ne $script:LauncherVersion
if (-not $Snapshot) { $cfg.ui.lastSeenVersion = $script:LauncherVersion; Save-Config $cfg }
$script:loading = $false
$script:session = $null
$script:build = $null
$script:jobs = New-Object System.Collections.ArrayList

function Set-Status([string]$t) { $ui.StatusBar.Text = "$(Get-Date -Format HH:mm)  $t" }
function Show-Message([string]$t, [string]$title = 'VIctory Launcher') { [void][Windows.MessageBox]::Show($window, $t, $title) }
function Ask([string]$t) { [Windows.MessageBox]::Show($window, $t, 'VIctory Launcher', 'YesNo', 'Question') -eq 'Yes' }

# Runs a script block on a runspace of its own; $done gets its result on the UI thread (polled by the timer).
function Start-Background([scriptblock]$work, [object[]]$arguments, [scriptblock]$done) {
  $ps = [powershell]::Create()
  $libs = @('Switches', 'Config', 'Engine', 'Update', 'System', 'Agility') | ForEach-Object { Join-Path $PSScriptRoot "lib\$_.ps1" }
  # One script: the libraries dot-sourced into its scope, then the work run as a child of it (it sees them).
  [void]$ps.AddScript({ param($libs, $work, $workArgs) foreach ($l in $libs) { . $l }; & ([scriptblock]::Create($work)) @workArgs })
  [void]$ps.AddArgument($libs).AddArgument($work.ToString()).AddArgument(@($arguments))
  [void]$script:jobs.Add(@{ Ps = $ps; Handle = $ps.BeginInvoke(); Done = $done })
}

# ---- combo / config helpers ---------------------------------------------------------------------------------
function Set-Combo($box, $value) {
  foreach ($i in $box.Items) { if ("$($i.Content)" -eq "$value") { $box.SelectedItem = $i; return } }
  $item = New-Object Windows.Controls.ComboBoxItem; $item.Content = "$value"; [void]$box.Items.Add($item); $box.SelectedItem = $item
}
function Get-Combo($box) { if ($box.SelectedItem) { "$($box.SelectedItem.Content)" } else { '' } }

function Set-UiFromConfig {
  $script:loading = $true
  try {
    $g = $cfg.graphics; $p = $cfg.performance
    $ui.PresetList.SelectedItem = @($ui.PresetList.Items | Where-Object { $_.Name -eq $cfg.preset })[0]
    Set-Combo $ui.ConsoleBox $g.console; Set-Combo $ui.OutputBox $g.output
    $ui.SharpenSlider.Value = [double]$g.sharpen; $ui.DehazeSlider.Value = [double]$g.dehaze
    Set-Combo $ui.AnisoBox $g.maxAniso; Set-Combo $ui.OverlayBox $(if ($g.overlay) { $g.overlay } else { 'full' }); Set-Combo $ui.DropMipsBox $g.dropMips; Set-Combo $ui.BudgetBox $g.textureBudgetMB
    $ui.KeepSlider.Value = [double]$g.textureKeepS; $ui.FrameGenCheck.IsChecked = [bool]$g.frameGen; Set-Combo $ui.FrameGenXBox $g.frameGenX
    $ui.PresentsBehindCheck.IsChecked = [bool]$p.presentsBehind; Set-Combo $ui.PresentsAheadBox $p.presentsAhead
    Set-Combo $ui.HeapThreadsBox $p.heapPassThreads; $ui.ListPoolCheck.IsChecked = [bool]$p.listUploadPool
    $ui.FillAheadCheck.IsChecked = [bool]$p.fillAheadKeep; $ui.CardSyncCheck.IsChecked = [bool]$p.cardSyncBatch
    $ui.SmallTexCheck.IsChecked = [bool]$p.smallTextures; $ui.UploadGuardCheck.IsChecked = [bool]$p.uploadGuard
    $ui.AmbientSettleCheck.IsChecked = [bool]$p.ambientSettle; $ui.AsyncPresentCheck.IsChecked = [bool]$p.asyncPresent
    $ui.HelperPrioCheck.IsChecked = [bool]$p.helperPriority; Set-Combo $ui.BakeMBBox $p.bakeSourcesMB; Set-Combo $ui.PriorityBox $p.processPriority
    Set-Combo $ui.LogLevelBox $cfg.advanced.logLevel
    $ui.AutoCheckCheck.IsChecked = [bool]$cfg.updates.autoCheck; $ui.AutoLauncherCheck.IsChecked = [bool]$cfg.updates.autoInstallLauncher; $ui.AutoEngineCheck.IsChecked = [bool]$cfg.updates.autoInstallEngine; $ui.AutoBuildCheck.IsChecked = [bool]$cfg.updates.autoBuildEngine; $ui.AutoPrebuildCheck.IsChecked = [bool]$cfg.updates.autoPrebuild; $ui.RepoBox.Text = $cfg.updates.repo; $ui.BranchBox.Text = $cfg.updates.branch
    Set-Combo $ui.ProfileBox $cfg.updates.profile
    $ui.GamePath.Text = $cfg.paths.game; $ui.EnginePath.Text = $cfg.paths.engine; $ui.SourcePath.Text = $cfg.paths.source
    $ui.DataPath.Text = $cfg.paths.data; $ui.CachePath.Text = $cfg.paths.cache; $ui.LogsPath.Text = $cfg.paths.logs
    Set-Combo $ui.KeepSessionsBox $cfg.ui.keepSessions; $ui.MinimizeCheck.IsChecked = [bool]$cfg.ui.minimizeOnPlay
  } finally { $script:loading = $false }
  Update-Labels; Update-Overrides; Update-Env; Update-PathProblems
}

function Update-Labels {
  $ui.SharpenValue.Text = '{0:0.00}' -f $ui.SharpenSlider.Value
  $ui.DehazeValue.Text = '{0:0.00}' -f $ui.DehazeSlider.Value
  $ui.KeepValue.Text = '{0:0} s' -f $ui.KeepSlider.Value
}

# Reads the Graphics and Performance pages into the config; any change there makes the preset Custom.
function Read-Pages {
  if ($script:loading) { return }
  $g = $cfg.graphics; $p = $cfg.performance
  $g.console = Get-Combo $ui.ConsoleBox; $g.output = Get-Combo $ui.OutputBox
  $g.sharpen = [Math]::Round($ui.SharpenSlider.Value, 2); $g.dehaze = [Math]::Round($ui.DehazeSlider.Value, 2)
  $g.maxAniso = [int](Get-Combo $ui.AnisoBox); $g.overlay = Get-Combo $ui.OverlayBox; $g.dropMips = [int](Get-Combo $ui.DropMipsBox); $g.textureBudgetMB = [int](Get-Combo $ui.BudgetBox)
  $g.textureKeepS = [int]$ui.KeepSlider.Value; $g.frameGen = [bool]$ui.FrameGenCheck.IsChecked; $g.frameGenX = [int](Get-Combo $ui.FrameGenXBox)
  $p.presentsBehind = [bool]$ui.PresentsBehindCheck.IsChecked; $p.presentsAhead = [int](Get-Combo $ui.PresentsAheadBox)
  $p.heapPassThreads = [int](Get-Combo $ui.HeapThreadsBox); $p.listUploadPool = [bool]$ui.ListPoolCheck.IsChecked
  $p.fillAheadKeep = [bool]$ui.FillAheadCheck.IsChecked; $p.cardSyncBatch = [bool]$ui.CardSyncCheck.IsChecked
  $p.smallTextures = [bool]$ui.SmallTexCheck.IsChecked; $p.uploadGuard = [bool]$ui.UploadGuardCheck.IsChecked
  $p.ambientSettle = [bool]$ui.AmbientSettleCheck.IsChecked; $p.asyncPresent = [bool]$ui.AsyncPresentCheck.IsChecked
  $p.helperPriority = [bool]$ui.HelperPrioCheck.IsChecked; $p.bakeSourcesMB = [int](Get-Combo $ui.BakeMBBox); $p.processPriority = Get-Combo $ui.PriorityBox
  if ($cfg.preset -ne 'Custom') {
    $cfg.preset = 'Custom'
    $script:loading = $true; $ui.PresetList.SelectedItem = @($ui.PresetList.Items | Where-Object { $_.Name -eq 'Custom' })[0]; $script:loading = $false
  }
  Update-Labels; Save-Config $cfg; Update-Env; Set-Status 'Saved. Preset: Custom.'
}

function Update-Env {
  $e = Get-GameEnvironment $cfg
  $ui.EffectiveEnv.Text = (($e.GetEnumerator() | ForEach-Object {
    $v = "$($_.Value)"; if ($v.Length -gt 90) { $v = $v.Substring(0, 87) + '...' }; '{0}={1}' -f $_.Key, $v }) -join "`r`n")
}

function Update-Overrides {
  $ui.OverridesList.Items.Clear()
  foreach ($k in @($cfg.advanced.overrides.Keys)) {
    [void]$ui.OverridesList.Items.Add([pscustomobject]@{ Key = $k; Value = $(if ("$($cfg.advanced.overrides[$k])" -eq '') { '(removed)' } else { $cfg.advanced.overrides[$k] }) })
  }
}

function Update-PathProblems {
  $pp = @(Test-Paths $cfg)
  $ui.PathProblems.Text = ($pp -join "`n")
  try { $ui.PerfTips.Text = (@(Get-PerformanceTips $cfg) | ForEach-Object { "Tip: $_" }) -join "`n" } catch {}
  $ui.SetupPCPlay.Visibility = if (-not $cfg.paths.engine -or -not (Test-Path -LiteralPath $cfg.paths.engine)) { 'Visible' } else { 'Collapsed' }
  $ui.PlayButton.IsEnabled = ($pp.Count -eq 0) -and -not $script:session
}

# ---- presets ------------------------------------------------------------------------------------------------
foreach ($name in $script:Presets.Keys) {
  $desc = $script:Presets[$name]
  if ($name -eq 'Auto') { try { $desc = "$desc $(Get-AutoSummary)" } catch {} }
  [void]$ui.PresetList.Items.Add([pscustomobject]@{ Name = $name; Description = $desc })
}
$ui.PresetList.Add_SelectionChanged({
  if ($script:loading -or -not $ui.PresetList.SelectedItem) { return }
  $name = $ui.PresetList.SelectedItem.Name
  if ($name -eq $cfg.preset) { return }
  Set-Preset $cfg $name
  Save-Config $cfg; Set-UiFromConfig; Set-Status "Preset: $name"
})

# ---- navigation ---------------------------------------------------------------------------------------------
$nav = @('NavPlay', 'NavGraphics', 'NavPerf', 'NavAdvanced', 'NavLogs', 'NavUpdates', 'NavTools', 'NavPaths')
foreach ($n in $nav) {
  $ui[$n].Add_Checked({ $i = [array]::IndexOf($nav, $this.Name); $ui.Pages.SelectedIndex = $i; Enter-Page $i })
}
function Enter-Page([int]$i) {
  switch ($i) {
    4 { Update-SessionsList }
    6 { Update-Tools }
    5 { Update-UpdateTexts }
  }
}

# ---- graphics / performance events --------------------------------------------------------------------------
foreach ($n in 'ConsoleBox', 'OutputBox', 'AnisoBox', 'DropMipsBox', 'BudgetBox', 'FrameGenXBox', 'PresentsAheadBox', 'HeapThreadsBox', 'BakeMBBox', 'PriorityBox') {
  $ui[$n].Add_SelectionChanged({ Read-Pages })
}
foreach ($n in 'SharpenSlider', 'DehazeSlider', 'KeepSlider') { $ui[$n].Add_ValueChanged({ Read-Pages }) }
# The stats box is a taste, not a speed setting: it does not make the preset Custom.
$ui.OverlayBox.Add_SelectionChanged({ if (-not $script:loading) { $cfg.graphics.overlay = Get-Combo $ui.OverlayBox; Save-Config $cfg; Update-Env; Set-Status "Stats box: $($cfg.graphics.overlay) (F1 in the game cycles it)." } })
foreach ($n in 'FrameGenCheck', 'PresentsBehindCheck', 'ListPoolCheck', 'FillAheadCheck', 'CardSyncCheck', 'SmallTexCheck', 'UploadGuardCheck', 'AmbientSettleCheck', 'AsyncPresentCheck', 'HelperPrioCheck') {
  $ui[$n].Add_Click({ Read-Pages })
}

# ---- advanced ------------------------------------------------------------------------------------------------
function Show-Catalog {
  $q = $ui.CatalogSearch.Text.Trim()
  $ui.CatalogList.Items.Clear()
  foreach ($s in $script:SwitchCatalog) {
    if (-not $q -or $s.n -like "*$q*" -or $s.d -like "*$q*") { [void]$ui.CatalogList.Items.Add([pscustomobject]$s) }
  }
}
Show-Catalog
$ui.CatalogSearch.Add_TextChanged({ Show-Catalog })
$ui.CatalogList.Add_MouseDoubleClick({
  if ($ui.CatalogList.SelectedItem) {
    $ui.OverrideKey.Text = $ui.CatalogList.SelectedItem.n
    $e = Get-GameEnvironment $cfg; $ui.OverrideValue.Text = "$($e[$ui.CatalogList.SelectedItem.n])"; $ui.OverrideValue.Focus()
  }
})
$ui.OverridesList.Add_SelectionChanged({
  if ($ui.OverridesList.SelectedItem) { $ui.OverrideKey.Text = $ui.OverridesList.SelectedItem.Key; $ui.OverrideValue.Text = "$($cfg.advanced.overrides[$ui.OverridesList.SelectedItem.Key])" }
})
$ui.AddOverride.Add_Click({
  $k = $ui.OverrideKey.Text.Trim().ToUpperInvariant()
  if ($k -notmatch '^(VICTORY|WHIPLASH)_[A-Z0-9_]+$|^NO_COLOR$') { Show-Message 'A switch name looks like VICTORY_SOMETHING.'; return }
  $cfg.advanced.overrides[$k] = $ui.OverrideValue.Text.Trim(); $cfg.preset = 'Custom'
  Save-Config $cfg; Update-Overrides; Update-Env; Set-Status "Override set: $k"
})
$ui.RemoveOverride.Add_Click({
  $k = $ui.OverrideKey.Text.Trim().ToUpperInvariant()
  if ($cfg.advanced.overrides.Contains($k)) { $cfg.advanced.overrides.Remove($k); Save-Config $cfg; Update-Overrides; Update-Env; Set-Status "Override removed: $k" }
})
$ui.LogLevelBox.Add_SelectionChanged({ if (-not $script:loading) { $cfg.advanced.logLevel = Get-Combo $ui.LogLevelBox; Save-Config $cfg; Update-Env } })
$ui.CopyEnv.Add_Click({ [Windows.Clipboard]::SetText($ui.EffectiveEnv.Text); Set-Status 'Copied.' })
$ui.ExportProfile.Add_Click({
  $d = New-Object Microsoft.Win32.SaveFileDialog; $d.Filter = 'Settings (*.json)|*.json'; $d.FileName = "victory-settings-$($cfg.preset -replace ' ', '').json"
  if ($d.ShowDialog($window)) {
    $copy = ConvertTo-Hashtable ($cfg | ConvertTo-Json -Depth 8 | ConvertFrom-Json); $copy.paths = [ordered]@{}   # paths are this PC's own
    $copy | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $d.FileName -Encoding UTF8; Set-Status "Exported to $($d.FileName)"
  }
})
$ui.ImportProfile.Add_Click({
  $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = 'Settings (*.json)|*.json'
  if ($d.ShowDialog($window)) {
    try {
      $in = ConvertTo-Hashtable (Get-Content -LiteralPath $d.FileName -Raw | ConvertFrom-Json)
      foreach ($k in 'preset', 'graphics', 'performance', 'advanced') { if ($in.Contains($k)) { $cfg[$k] = Merge-Config (New-DefaultConfig)[$k] $in[$k] } }
      if ($cfg.advanced.overrides -isnot [Collections.IDictionary]) { $cfg.advanced.overrides = [ordered]@{} }
      Save-Config $cfg; Set-UiFromConfig; Set-Status "Imported $($d.FileName)"
    } catch { Show-Message "That file could not be read: $($_.Exception.Message)" }
  }
})
$ui.ResetAll.Add_Click({
  if (Ask 'Reset every setting to the Fast preset? Paths stay.') {
    $paths = $cfg.paths; $script:cfg = New-DefaultConfig; $cfg.paths = $paths; Save-Config $cfg; Set-UiFromConfig; Set-Status 'Reset to Fast.'
  }
})

# ---- play ----------------------------------------------------------------------------------------------------
$ui.PlayButton.Add_Click({
  try {
    if (-not $cfg.ui.reportNoticeShown) {
      $cfg.ui.reportNoticeShown = $true; Save-Config $cfg
      if ($cfg.ui.sendReports) { Show-Message "After each play the launcher sends a short report to the developer (Real_Xaros): your PC's parts, your settings, the fps and the last lines of the game's log. Your user name and your folders are left out. It is how the next optimizations are found.`n`nTurn it off any time on the Logs page (Send a report after each play)." 'Session reports' }
    }
    if ($script:prebuild -and -not $script:prebuild.HasExited) {
      # The pre-build runs the engine's translator: stopped (what it made is kept), so the game starts alone.
      $pid0 = $script:prebuild.Id
      Get-CimInstance Win32_Process -Filter "ParentProcessId=$pid0" -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
      Stop-Process -Id $pid0 -Force -ErrorAction SilentlyContinue
      Start-Sleep -Milliseconds 500
      Write-LauncherLog 'Shader pre-build stopped for PLAY (what it made is kept).'
    }
    $script:session = Start-Game $cfg
    $script:sessionStart = Get-Date
    $ui.PlayButton.IsEnabled = $false; $ui.StopButton.IsEnabled = $true
    $ui.LiveFps.Text = '-'; $ui.LiveMs.Text = '-'; $ui.LiveVram.Text = '-'; $ui.LiveProblems.Text = ''; $ui.FpsLine.Points.Clear()
    $ui.PlayStatus.Text = "Running ($($cfg.preset)). The first minutes are loading; fps settles after that."
    Set-Status "Started: $($script:session.Dir)"
    if ($cfg.ui.minimizeOnPlay) { $window.WindowState = 'Minimized' }
  } catch { Show-Message $_.Exception.Message 'Cannot start'; Write-LauncherLog "start failed: $($_.Exception.Message)" }
})
$ui.StopButton.Add_Click({
  if ($script:session -and (Ask 'Stop the game? Progress since the last save is lost.')) { try { Stop-Process -Id $script:session.Process.Id -Force } catch {} }
})

function Update-Live {
  $s = $script:session
  Update-Session $s
  if ($s.Fps.Count) {
    $ui.LiveFps.Text = '{0:0.0}' -f $s.Fps[$s.Fps.Count - 1]; $ui.LiveMs.Text = '{0:0}' -f $s.Ms[$s.Ms.Count - 1]
    $w = [Math]::Max(10, $ui.FpsCanvas.ActualWidth); $h = [Math]::Max(10, $ui.FpsCanvas.ActualHeight)
    $vals = @($s.Fps | Select-Object -Last 120); $max = [Math]::Max(12, ($vals | Measure-Object -Maximum).Maximum * 1.15)
    $pts = New-Object Windows.Media.PointCollection
    for ($i = 0; $i -lt $vals.Count; $i++) { $pts.Add((New-Object Windows.Point(($i * $w / 119), ($h - $vals[$i] / $max * $h)))) }
    $ui.FpsLine.Points = $pts
  }
  if ($s.Vram) { $ui.LiveVram.Text = "$($s.Vram)" }
  $ui.LiveTime.Text = '{0:mm\:ss}' -f ((Get-Date) - $script:sessionStart)
  if ($s.Problems.Count) {
    $ui.LiveProblems.Text = "Problem in the log: $($s.Problems -join ', '). If the game closed, try the Safe preset and make a report (Logs page)."
  }
  if ($s.Process.HasExited) {
    $sum = Close-Session $s
    $script:session = $null
    $ui.StopButton.IsEnabled = $false; Update-PathProblems
    $ui.PlayStatus.Text = "Game closed (exit $($sum.exitCode))."
    $ui.LastSession.Text = "Median {0:0.0} fps, best {1:0.0} fps, {2} MB VRAM. {3}" -f $sum.fpsMedian, $sum.fpsBest, $sum.vramMB, $(if ($sum.problems.Count) { 'Problems: ' + ($sum.problems -join ', ') } else { 'No problems seen in the log.' })
    if ($window.WindowState -eq 'Minimized') { $window.WindowState = 'Normal' }
    if ($cfg.ui.sendReports) {
      $dirDone = $s.Dir
      Start-Background { param($c, $d, $sm, $v) Send-SessionReport $c $d $sm $v } @($cfg, $dirDone, $sum, $script:LauncherVersion) {
        param($r, $err)
        if ($err) { Write-LauncherLog "report not sent: $err"; Set-Status 'The session report could not be sent (no internet?).' }
        else { Write-LauncherLog "session report: $r"; if ($r -eq 'sent') { Set-Status 'Session report sent to the developer (turn this off on the Logs page).' } }
        Limit-Sessions $cfg
      }
    } else { Limit-Sessions $cfg }
  }
}

# ---- logs ----------------------------------------------------------------------------------------------------
function Update-SessionsList {
  $ui.SessionsList.Items.Clear()
  foreach ($s in Get-Sessions $cfg) { [void]$ui.SessionsList.Items.Add($s) }
  if ($ui.SessionsList.Items.Count) { $ui.SessionsList.SelectedIndex = 0 }
}
function Show-Log {
  $s = $ui.SessionsList.SelectedItem
  if (-not $s) { $ui.LogView.Text = ''; return }
  $log = Join-Path $s.Path 'log.txt'
  if (-not (Test-Path -LiteralPath $log)) { $ui.LogView.Text = '(no log)'; return }
  $lines = Get-Content -LiteralPath $log -Tail 4000
  $f = $ui.LogFilter.Text.Trim()
  if ($f) { $lines = $lines | Where-Object { $_ -like "*$f*" } }
  $ui.LogView.Text = ($lines -join "`r`n"); $ui.LogView.ScrollToEnd()
}
$ui.SessionsList.Add_SelectionChanged({ Show-Log })
$ui.LogFilter.Add_TextChanged({ Show-Log })
$ui.FilterErrors.Add_Click({ $ui.LogFilter.Text = 'ERROR' })
$ui.FilterFps.Add_Click({ $ui.LogFilter.Text = 'ms/frame' })
$ui.RefreshLogs.Add_Click({ Update-SessionsList })
$ui.OpenLogFolder.Add_Click({ $p = if ($ui.SessionsList.SelectedItem) { $ui.SessionsList.SelectedItem.Path } else { $cfg.paths.logs }; if (Test-Path $p) { Start-Process explorer.exe $p } })
$ui.LauncherLog.Add_Click({ $p = Join-Path $script:AppHome 'launcher.log'; if (Test-Path $p) { Start-Process notepad.exe $p } })
$ui.SendReports.IsChecked = [bool]$cfg.ui.sendReports
$ui.SendReports.Add_Click({ $cfg.ui.sendReports = [bool]$ui.SendReports.IsChecked; Save-Config $cfg; Set-Status $(if ($cfg.ui.sendReports) { 'Session reports will be sent after each play.' } else { 'Session reports are off.' }) })
$ui.MakeReport.Add_Click({
  try {
    $dir = if ($ui.SessionsList.SelectedItem) { $ui.SessionsList.SelectedItem.Path } else { '' }
    $zip = New-Report $cfg $dir $ui.ReportNote.Text
    Start-Process explorer.exe "/select,`"$zip`""
    Set-Status "Report saved: $zip (your user name is removed from paths)."
  } catch { Show-Message "The report could not be made: $($_.Exception.Message)" }
})

# ---- updates -------------------------------------------------------------------------------------------------
function Update-UpdateTexts {
  $ui.LauncherVersionText.Text = "Launcher $script:LauncherVersion"
  $local = Get-LocalHead $cfg
  $ui.LocalCommitText.Text = if ($local) { "Your source tree: $($local.Substring(0, 7))" } else { 'Your source tree: not a git checkout (set it on the Paths page to update the engine).' }
  $engineDate = if ($cfg.paths.engine -and (Test-Path -LiteralPath $cfg.paths.engine)) { (Get-Item -LiteralPath $cfg.paths.engine).LastWriteTime.ToString('dd MMM yyyy HH:mm') } else { 'not found' }
  $ui.LocalCommitText.Text += "    Engine built: $engineDate"
}
function Start-UpdateCheck([switch]$Quiet) {
  $ui.RemoteCommitText.Text = 'Checking GitHub ...'
  $c = $cfg
  Start-Background { param($c)
    $h = Get-RemoteHead $c; $local = Get-LocalHead $c
    $rel = $null; try { $rel = Get-LauncherRelease $c } catch {}
    $eng = $null; try { $eng = Get-EngineRelease $c } catch {}
    @{ Head = $h; Local = $local; Changes = @(Get-RemoteChanges $c $local); Release = $rel; Engine = $eng } } @($c) {
    param($r, $err)
    if ($err) { $ui.RemoteCommitText.Text = "Could not reach GitHub: $err"; return }
    $h = $r.Head
    $cfg.updates.lastChecked = (Get-Date).ToString('s'); Save-Config $cfg
    $ui.RemoteCommitText.Text = "GitHub ($($cfg.updates.branch)): $($h.Short)  $($h.Message)  ($($h.Date.ToString('dd MMM HH:mm')))"
    $behind = $r.Local -and $r.Local -ne $h.Sha
    $ui.ChangesView.Text = if (@($r.Changes).Count) { (@($r.Changes) | Sort-Object -Descending) -join "`r`n" } elseif ($behind) { "Newer commit available: $($h.Short) $($h.Message)" } else { 'The engine source is up to date.' }
    $rel = $r.Release
    $script:pendingRelease = $rel
    if ($rel -and $rel.Newer) {
      if ($rel.Notes) { $ui.ChangesView.Text = "Launcher $($rel.Version):`r`n$($rel.Notes)`r`n`r`nEngine:`r`n$($ui.ChangesView.Text)" }
      $inSource = $cfg.paths.source -and $PSScriptRoot.StartsWith($cfg.paths.source, [StringComparison]::OrdinalIgnoreCase)
      if ($cfg.updates.autoInstallLauncher -and -not $inSource) { Install-LauncherUpdate }
      else { Show-Banner "Launcher $($rel.Version) is out (you have $script:LauncherVersion): new presets and optimizations." 'Install update' { Install-LauncherUpdate } }
    } elseif (Test-EngineReleaseNewer $cfg $r.Engine) {
      $script:pendingEngine = $r.Engine
      if ($cfg.updates.autoInstallEngine -and -not $script:session) { Install-EngineUpdate }
      else { Show-Banner "A newer engine is out: '$($r.Engine.Name)' ($($r.Engine.MB) MB)." 'Download engine' { Install-EngineUpdate } }
    } elseif ($behind -and $cfg.updates.autoBuildEngine -and -not $script:session -and -not $script:build -and (Test-Git) -and (Get-Command cargo -ErrorAction SilentlyContinue)) {
      # The source tree is behind and this PC builds: pulled and built by itself (then the shaders, as above).
      Write-LauncherLog "Engine source behind ($($h.Short)): updating and building by itself."
      Show-Banner "Engine update ($($h.Message)): building it in the background ..." 'Updates page' { $ui.NavUpdates.IsChecked = $true }
      Start-Build
    } elseif ($behind) {
      $n = @($r.Changes).Count
      Show-Banner "Engine update available: $(if ($n) { "$n new commit(s), " })newest '$($h.Message)'." 'Update engine' { $ui.NavUpdates.IsChecked = $true; Start-Build }
    } else { $ui.UpdateBanner.Visibility = 'Collapsed' }
    Set-Status $(if ($behind -or ($rel -and $rel.Newer)) { 'An update is available.' } else { 'Up to date.' })
  }
}

# The banner above the Play page: a line and one button that does what it says.
$script:bannerAction = { $ui.NavUpdates.IsChecked = $true }
function Show-Banner([string]$text, [string]$button, [scriptblock]$action) {
  $ui.UpdateBannerText.Text = $text; $ui.UpdateBannerButton.Content = $button
  $script:bannerAction = $action; $ui.UpdateBanner.Visibility = 'Visible'
}

# Fetches the new launcher files in the background, then offers a restart (settings and logs stay).
function Install-LauncherUpdate {
  $v = $script:pendingRelease.Version
  Show-Banner "Installing launcher $v ..." 'Updates page' { $ui.NavUpdates.IsChecked = $true }
  Start-Background { param($c) Update-LauncherFiles $c } @($cfg) {
    param($msg, $err)
    $v = $script:pendingRelease.Version
    if ($err) { Show-Banner "Launcher $v is out, but installing it failed: $err" 'Try again' { Install-LauncherUpdate }; return }
    # No game running: the new launcher starts at once (settings and logs stay).
    if (-not $script:session) { Restart-Launcher; return }
    Show-Banner "Launcher $v installed: new presets and optimizations. Restart to use it." 'Restart now' { Restart-Launcher }
  }
}

# Downloads and installs the latest engine release in the background (checked against its SHA256 sums).
function Install-EngineUpdate {
  if ($script:session) { Show-Message 'Close the game first; then the engine can be updated.'; return }
  $rel = $script:pendingEngine
  Show-Banner "Downloading the engine '$($rel.Name)' ..." 'Updates page' { $ui.NavUpdates.IsChecked = $true }
  Start-Background { param($c, $rel) $m = Install-EngineRelease $c $rel; @{ Message = $m; Tag = $c.updates.engineRelease } } @($cfg, $rel) {
    param($r, $err)
    if ($err) { Show-Banner "The engine update failed: $err" 'Try again' { Install-EngineUpdate }; return }
    $cfg.updates.engineRelease = $r.Tag; Save-Config $cfg
    try { Update-UpdateTexts } catch {}
    if ($cfg.updates.autoPrebuild) { Start-PrebuildShaders -Auto }
    else { Show-Banner $r.Message 'Pre-build shaders' { $ui.NavUpdates.IsChecked = $true; Start-PrebuildShaders } }
  }
}

function Restart-Launcher {
  if ($script:session) { Show-Message 'Close the game first; the launcher restarts after.'; return }
  Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"{0}"' -f $PSCommandPath))
  $window.Close()
}
$ui.CheckUpdates.Add_Click({ Start-UpdateCheck })
$ui.UpdateBannerButton.Add_Click({ & $script:bannerAction })
$ui.AutoCheckCheck.Add_Click({ $cfg.updates.autoCheck = [bool]$ui.AutoCheckCheck.IsChecked; Save-Config $cfg })
$ui.AutoLauncherCheck.Add_Click({ $cfg.updates.autoInstallLauncher = [bool]$ui.AutoLauncherCheck.IsChecked; Save-Config $cfg })
$ui.AutoEngineCheck.Add_Click({ $cfg.updates.autoInstallEngine = [bool]$ui.AutoEngineCheck.IsChecked; Save-Config $cfg })
$ui.AutoBuildCheck.Add_Click({ $cfg.updates.autoBuildEngine = [bool]$ui.AutoBuildCheck.IsChecked; Save-Config $cfg })
$ui.AutoPrebuildCheck.Add_Click({ $cfg.updates.autoPrebuild = [bool]$ui.AutoPrebuildCheck.IsChecked; Save-Config $cfg })
$ui.DownloadEngine.Add_Click({
  Set-Status 'Looking for the latest engine release ...'
  Start-Background { param($c) Get-EngineRelease $c } @($cfg) {
    param($rel, $err)
    if ($err -or -not $rel) { Show-Message "No engine release could be found: $err"; return }
    $script:pendingEngine = $rel
    Install-EngineUpdate
  }
})
$ui.RepoBox.Add_LostFocus({ if ($ui.RepoBox.Text -match '^[\w.-]+/[\w.-]+$') { $cfg.updates.repo = $ui.RepoBox.Text; Save-Config $cfg } })
$ui.BranchBox.Add_LostFocus({ if ($ui.BranchBox.Text -match '^[\w./-]+$') { $cfg.updates.branch = $ui.BranchBox.Text; Save-Config $cfg } })
$ui.ProfileBox.Add_SelectionChanged({ if (-not $script:loading) { $cfg.updates.profile = Get-Combo $ui.ProfileBox; Save-Config $cfg } })
function Start-Build([switch]$NoPull) {
  if ($script:session) { Show-Message 'Close the game first.'; return }
  if (-not $cfg.paths.engine) { $cfg.paths.engine = Join-Path $script:AppHome 'engine\victory.exe'; $ui.EnginePath.Text = $cfg.paths.engine; Save-Config $cfg }
  if (-not $cfg.paths.source -or -not (Test-Path -LiteralPath (Join-Path $cfg.paths.source 'Cargo.toml'))) {
    $own = Join-Path $script:AppHome 'source'
    if (Test-Path -LiteralPath (Join-Path $own 'Cargo.toml')) { $cfg.paths.source = $own; $ui.SourcePath.Text = $own; Save-Config $cfg }
    else {
      # No source yet: it is fetched first (git clone of the launcher's repository), then the build starts.
      try {
        $script:build = Start-SourceClone $cfg; $script:build.ThenBuild = $true
        $ui.BuildLogView.Text = "No source tree yet: getting it from github.com/$($cfg.updates.repo) first ...`r`n"
        $ui.GetSource.IsEnabled = $false; $ui.UpdateEngine.IsEnabled = $false; $ui.BuildOnly.IsEnabled = $false
        Set-Status 'Getting the source, then building ...'
      } catch { Show-Message $_.Exception.Message }
      return
    }
  }
  $script:build = Start-EngineUpdate $cfg -NoPull:$NoPull
  $ui.BuildLogView.Text = ''; $ui.UpdateEngine.IsEnabled = $false; $ui.BuildOnly.IsEnabled = $false; $ui.PlayButton.IsEnabled = $false
  Set-Status 'Building the engine ...'
}
$ui.UpdateEngine.Add_Click({ Start-Build })
# Set up my PC: a visible window that installs the build tools (winget), clones and builds; the paths are
# taken when it finishes.
function Start-SetupPC {
  if ($script:setup -and -not $script:setup.HasExited) { Show-Message 'Setup is already running in its own window.'; return }
  if (-not (Ask "Set up this PC to build the engine?`n`nInstalls Git, Rust and the Visual Studio C++ build tools if missing (Windows asks for approval once), gets the source and builds victory.exe. About 10 GB and 20-40 minutes. It runs in a window of its own.")) { return }
  $script:setup = Start-Process -FilePath 'powershell.exe' -PassThru -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
    ('"{0}"' -f (Join-Path $PSScriptRoot 'lib\Setup-PC.ps1')), '-Repo', $cfg.updates.repo, '-Branch', $cfg.updates.branch)
  Set-Status 'Setting up this PC in its own window ...'
}
$ui.SetupPC.Add_Click({ Start-SetupPC })
$ui.SetupPCPlay.Add_Click({ Start-SetupPC })
# Pre-build shaders: a visible window that translates every shader into the cache with the saved settings.
function Start-PrebuildShaders([switch]$Auto) {
  if ($Auto) {
    # After an engine update, by itself (Updates page: Pre-build shaders after engine updates): minimized, below
    # normal priority, nothing asked. With the cache full it takes seconds; after a translator change minutes.
    if ($script:session -or ($script:prebuild -and -not $script:prebuild.HasExited)) { return }
    if (-not $cfg.paths.engine -or -not (Test-Path -LiteralPath $cfg.paths.engine) -or -not $cfg.paths.game) { return }
    Save-Config $cfg
    $script:prebuild = Start-Process -FilePath 'powershell.exe' -PassThru -WindowStyle Minimized -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
      ('"{0}"' -f (Join-Path $PSScriptRoot 'lib\Prebuild-Shaders.ps1')), '-Auto')
    Write-LauncherLog 'Shader pre-build started by itself after an engine update.'
    Show-Banner 'Engine updated; the shaders are being pre-built in the background (a minimized window). PLAY stops it if you start before it ends.' 'Updates page' { $ui.NavUpdates.IsChecked = $true }
    return
  }
  if ($script:session) { Show-Message 'Close the game first.'; return }
  if ($script:prebuild -and -not $script:prebuild.HasExited) { Show-Message 'The shader pre-build is already running in its own window.'; return }
  if (-not $cfg.paths.engine -or -not (Test-Path -LiteralPath $cfg.paths.engine)) { Show-Message 'No engine yet: press Set up my PC first.'; return }
  if (-not (Ask "Pre-build the shader cache now?`n`nTranslates every shader of the game into the cache with your saved settings, so the game does not stall on them while you play. Needed once (and after an engine update that changes the shader translator). About 5-15 minutes with the CPU busy; it runs in a window of its own and you can stop it any time.")) { return }
  Save-Config $cfg
  $script:prebuild = Start-Process -FilePath 'powershell.exe' -PassThru -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
    ('"{0}"' -f (Join-Path $PSScriptRoot 'lib\Prebuild-Shaders.ps1')))
  Write-LauncherLog 'Shader pre-build started.'
  Set-Status 'Pre-building shaders in their own window ...'
}
$ui.PrebuildShaders.Add_Click({ Start-PrebuildShaders })
$ui.PrebuildShadersPlay.Add_Click({ Start-PrebuildShaders })
$ui.GetSource.Add_Click({
  if ($script:build) { return }
  try {
    $script:build = Start-SourceClone $cfg
    $ui.BuildLogView.Text = "Cloning github.com/$($cfg.updates.repo) into $($script:build.Dest) ...`r`n"
    $ui.GetSource.IsEnabled = $false; $ui.UpdateEngine.IsEnabled = $false; $ui.BuildOnly.IsEnabled = $false
    Set-Status 'Getting the source ...'
  } catch { Show-Message $_.Exception.Message }
})
$ui.BuildOnly.Add_Click({ Start-Build -NoPull })
$ui.UpdateLauncher.Add_Click({ try { Show-Message (Update-LauncherFiles $cfg) } catch { Show-Message "Launcher update failed: $($_.Exception.Message)" } })
$ui.Uninstall.Add_Click({
  if ($script:session) { Show-Message 'Close the game first.'; return }
  Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f (Join-Path $PSScriptRoot 'lib\Uninstall.ps1'))) -WorkingDirectory $env:TEMP
})
$ui.Rollback.Add_Click({ if (Ask 'Put the previous engine back?') { Show-Message (Restore-PreviousEngine $cfg); Update-UpdateTexts } })
function Update-BuildLog {
  $b = $script:build
  try {
    $fs = [IO.File]::Open($b.Log, 'Open', 'Read', 'ReadWrite')
    try { $null = $fs.Seek($b.Offset, 'Begin'); $t = (New-Object IO.StreamReader($fs)).ReadToEnd(); $b.Offset = $fs.Position } finally { $fs.Dispose() }
    if ($t) { $ui.BuildLogView.AppendText($t); $ui.BuildLogView.ScrollToEnd() }
  } catch {}
  if ($b.Process.HasExited) {
    $ok = $b.Process.ExitCode -eq 0
    if ($b.Clone) {
      $script:build = $null; $ui.GetSource.IsEnabled = $true; $ui.UpdateEngine.IsEnabled = $true; $ui.BuildOnly.IsEnabled = $true
      if ($ok) {
        $cfg.paths.source = $b.Dest; $ui.SourcePath.Text = $b.Dest
        if (-not $cfg.paths.engine) { $cfg.paths.engine = Join-Path $script:AppHome 'engine\victory.exe'; $ui.EnginePath.Text = $cfg.paths.engine }
        Save-Config $cfg; Update-UpdateTexts; Update-Env
        if ($b.ThenBuild) { $ui.BuildLogView.AppendText("`r`nSource ready. Building the engine ...`r`n"); Start-Build -NoPull; return }
        $ui.BuildLogView.AppendText("`r`nSource ready. Next: Update and build engine.`r`n")
        Set-Status 'Source ready: press Update and build engine.'
      } else { Set-Status 'The clone failed (see the log above).' }
      return
    }
    $script:build = $null; $ui.UpdateEngine.IsEnabled = $true; $ui.BuildOnly.IsEnabled = $true; Update-PathProblems; Update-UpdateTexts
    Set-Status $(if ($ok) { 'Engine updated.' } else { 'The engine build failed; the installed engine was not changed.' })
    if ($ok) {
      Start-UpdateCheck -Quiet
      # A new engine keeps its shaders under a new key: the cache is filled again before the first play.
      if ($cfg.updates.autoPrebuild) { Start-PrebuildShaders -Auto }
      else { Show-Banner 'Engine updated. Pre-build shaders now (5-15 min) so your first play does not stutter or show black textures.' 'Pre-build shaders' { Start-PrebuildShaders } }
    }
  }
}

# ---- tools ---------------------------------------------------------------------------------------------------
function Update-Tools {
  $ui.SystemView.Text = 'Checking ...'; $ui.HeavyAppsView.Text = '...'; $ui.FolderSizes.Text = 'Measuring folders ...'
  $c = $cfg
  Start-Background { param($c) @{
      System = (Get-SystemReport).GetEnumerator() | ForEach-Object { '{0,-16} {1}' -f $_.Key, $_.Value }
      Apps = Get-HeavyApps | ForEach-Object { '{0,8:N0} MB  {1}{2}' -f $_.MB, $_.Name, $(if ($_.Count -gt 1) { " ($($_.Count) processes)" }) }
      Sizes = 'Saves {0:N2} GB    Shader cache {1:N2} GB    Session logs {2:N2} GB' -f (Get-FolderSizeGB $c.paths.data), (Get-FolderSizeGB $c.paths.cache), (Get-FolderSizeGB $c.paths.logs)
    } } @($c) {
    param($r, $err)
    if ($err) { $ui.SystemView.Text = "Check failed: $err"; return }
    $ui.SystemView.Text = (@($r.System) -join "`r`n"); $ui.HeavyAppsView.Text = (@($r.Apps) -join "`r`n"); $ui.FolderSizes.Text = $r.Sizes
  }
}
$ui.RefreshSystem.Add_Click({ Update-Tools })
$ui.BackupSaves.Add_Click({ try { $z = Backup-Saves $cfg; Start-Process explorer.exe "/select,`"$z`""; Set-Status "Saves backed up: $z" } catch { Show-Message $_.Exception.Message } })
function Open-Folder($p) { if ($p -and (Test-Path -LiteralPath $p)) { Start-Process explorer.exe $p } else { Show-Message 'That folder is not set or does not exist.' } }
$ui.OpenSaves.Add_Click({ Open-Folder $cfg.paths.data })
$ui.OpenCache.Add_Click({ Open-Folder $cfg.paths.cache })
$ui.OpenEngine.Add_Click({ Open-Folder (Split-Path $cfg.paths.engine) })
$ui.OpenAppHome.Add_Click({ Open-Folder $script:AppHome })

# ---- paths ---------------------------------------------------------------------------------------------------
function Select-File($box, $filter) { $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = $filter; if ($box.Text) { try { $d.InitialDirectory = Split-Path $box.Text } catch {} }; if ($d.ShowDialog($window)) { $box.Text = $d.FileName } }
function Select-Folder($box) { $d = New-Object System.Windows.Forms.FolderBrowserDialog; if ($box.Text) { $d.SelectedPath = $box.Text }; if ($d.ShowDialog() -eq 'OK') { $box.Text = $d.SelectedPath } }
$ui.BrowseGame.Add_Click({ Select-File $ui.GamePath 'Game (game_*.exe)|game_*.exe|Programs (*.exe)|*.exe' })
$ui.BrowseEngine.Add_Click({ Select-File $ui.EnginePath 'victory.exe|victory.exe|Programs (*.exe)|*.exe' })
$ui.BrowseSource.Add_Click({ Select-Folder $ui.SourcePath })
$ui.BrowseData.Add_Click({ Select-Folder $ui.DataPath })
$ui.BrowseCache.Add_Click({ Select-Folder $ui.CachePath })
$ui.BrowseLogs.Add_Click({ Select-Folder $ui.LogsPath })
$ui.SavePaths.Add_Click({
  $cfg.paths.game = $ui.GamePath.Text.Trim(); $cfg.paths.engine = $ui.EnginePath.Text.Trim(); $cfg.paths.source = $ui.SourcePath.Text.Trim()
  $cfg.paths.data = $ui.DataPath.Text.Trim(); $cfg.paths.cache = $ui.CachePath.Text.Trim(); $cfg.paths.logs = $ui.LogsPath.Text.Trim()
  Repair-Paths $cfg
  $cfg.ui.keepSessions = [int](Get-Combo $ui.KeepSessionsBox); $cfg.ui.minimizeOnPlay = [bool]$ui.MinimizeCheck.IsChecked
  Save-Config $cfg; Update-PathProblems; Update-Env; Set-Status 'Paths saved.'
})
$ui.DetectPaths.Add_Click({ foreach ($k in 'game', 'engine', 'data', 'cache') { $cfg.paths[$k] = '' }; Find-Paths $cfg; Set-UiFromConfig; Set-Status 'Paths found again (not saved yet: press Save paths).' })

# ---- timer: live session, build log, background jobs ---------------------------------------------------------
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(1000)
$timer.Add_Tick({
  if ($script:session) { try { Update-Live } catch { Write-LauncherLog "live: $($_.Exception.Message)" } }
  if ($script:build) { Update-BuildLog }
  if ($cfg.updates.autoCheck -and -not $NoUpdateCheck -and -not $script:session -and -not $script:build -and
      -not ($script:prebuild -and -not $script:prebuild.HasExited) -and $script:lastAutoCheck -and ((Get-Date) - $script:lastAutoCheck).TotalMinutes -ge 30) {
    $script:lastAutoCheck = Get-Date
    try { Start-UpdateCheck -Quiet } catch {}
  }
  if ($script:setup -and $script:setup.HasExited) {
    $ok = $script:setup.ExitCode -eq 0; $script:setup = $null
    if ($ok) {
      $cfg.paths.source = Join-Path $script:AppHome 'source'; $cfg.paths.engine = Join-Path $script:AppHome 'engine\victory.exe'
      Save-Config $cfg; Set-UiFromConfig; Update-UpdateTexts
      Set-Status 'This PC is set up: the engine is built.'
      Show-Message 'Setup finished: the engine is built. Set your game on the Paths page if it is not found, then press PLAY.'
    } else { Set-Status 'Setup stopped (see its window for why).' }
  }
  foreach ($j in @($script:jobs)) {
    if ($j.Handle.IsCompleted) {
      [void]$script:jobs.Remove($j)
      $result = $null; $err = $null
      try { $out = $j.Ps.EndInvoke($j.Handle); $result = $out | Select-Object -Last 1; if ($j.Ps.Streams.Error.Count) { $err = "$($j.Ps.Streams.Error[0])" } } catch { $err = $_.Exception.InnerException.Message; if (-not $err) { $err = $_.Exception.Message } }
      $j.Ps.Dispose()
      try { & $j.Done $result $err } catch { Write-LauncherLog "job: $($_.Exception.Message)" }
    }
  }
})

# ---- start ---------------------------------------------------------------------------------------------------
$ui.SideVersion.Text = "Launcher $script:LauncherVersion by Real_Xaros`ngithub.com/$($cfg.updates.repo)"
Set-UiFromConfig
$ui.Pages.SelectedIndex = 0
$last = Get-Sessions $cfg | Select-Object -First 1
if ($last) { $ui.LastSession.Text = "$($last.When): $($last.Preset), median $($last.Fps) fps. $($last.Result)" }
$window.Add_ContentRendered({
  if ($Snapshot) {
    # Renders every page to a PNG in $Snapshot and closes (for the README and for checking the layout).
    New-Item -ItemType Directory -Force $Snapshot | Out-Null
    $ui.NavPaths.IsChecked = $true
    for ($i = 0; $i -lt $nav.Count; $i++) {
      $ui[$nav[$i]].IsChecked = $true
      $window.UpdateLayout()
      $window.Dispatcher.Invoke([Action] {}, 'ApplicationIdle')
      $w = [int]$window.ActualWidth; $h = [int]$window.ActualHeight
      $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap($w, $h, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
      $bmp.Render($window.Content)
      $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
      $fs = [IO.File]::Create((Join-Path $Snapshot ("{0}-{1}.png" -f $i, ($nav[$i] -replace '^Nav', '').ToLower())))
      $enc.Save($fs); $fs.Dispose()
    }
    $window.Close(); return
  }
  $timer.Start()
  if ($script:profileMoved) {
    Show-Banner "About 10% more fps is ready: engines are now built without the diagnostics timers. Press Update and build engine once, then Pre-build shaders (the shader cache is new for this build)." 'Go to Updates' {
      $ui.NavUpdates.IsChecked = $true
    }
  } elseif ($script:justUpdated) {
    Show-Banner "Updated to launcher $script:LauncherVersion: new presets and optimizations are in. See what is new on the Updates page." 'What is new' {
      $ui.NavUpdates.IsChecked = $true
      $cl = Join-Path $PSScriptRoot 'CHANGELOG.md'; if (Test-Path $cl) { $ui.ChangesView.Text = Get-Content -LiteralPath $cl -Raw }
    }
  }
  $script:lastAutoCheck = Get-Date
  if ($cfg.updates.autoCheck -and -not $NoUpdateCheck) { Start-UpdateCheck -Quiet }
  if ($cfg.ui.sendReports -and -not $Snapshot) {
    # Sessions from before this version were reported (or not) by the old one: only later ones are sent late.
    if (-not $cfg.ui.pendingSince) { $cfg.ui.pendingSince = (Get-Date).ToString('s'); Save-Config $cfg }
    Start-Background { param($c, $v) Send-PendingReports $c $v } @($cfg, $script:LauncherVersion) {
      param($r, $err) Write-LauncherLog "reports at start: $(if ($err) { $err } else { $r })"
    }
  }
  Update-UpdateTexts
  Set-Status $(if (@(Test-Paths $cfg).Count) { 'Some paths are missing: see the Paths page.' } else { 'Ready.' })
})
$window.Add_Closing({
  if ($script:session -and -not (Ask 'The game is still running. Close the launcher anyway? (The game keeps running.)')) { $_.Cancel = $true }
})
Write-LauncherLog "launcher $script:LauncherVersion started"
[void]$window.ShowDialog()
