# Updates from GitHub: the launcher's own files, and the engine (pulled and built from source, never a
# downloaded executable). The repository and branch are set on the Updates page.

$script:LauncherVersion = (Get-Content -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) 'VERSION') -ErrorAction SilentlyContinue | Select-Object -First 1)
if (-not $script:LauncherVersion) { $script:LauncherVersion = '1.2.0' }
$script:LauncherVersion = $script:LauncherVersion.Trim()
$script:LauncherFiles = @('VIctoryLauncher.ps1', 'Launch VIctory.cmd', 'Install.cmd', 'install.ps1', 'README.md', 'VERSION', 'CHANGELOG.md', 'files.txt', 'ui/Main.xaml',
  'lib/Switches.ps1', 'lib/Config.ps1', 'lib/Engine.ps1', 'lib/Update.ps1', 'lib/System.ps1', 'lib/Build-Engine.ps1', 'lib/Setup-PC.ps1',
  'lib/Prebuild-Shaders.ps1', 'lib/Agility.ps1', 'lib/Uninstall.ps1', 'data/rt_off_hashes.txt')

function Get-GitHubJson([string]$url) {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Invoke-RestMethod -Uri $url -Headers @{ 'User-Agent' = 'VIctoryLauncher'; Accept = 'application/vnd.github+json' } -TimeoutSec 15
}

# The newest commit on the branch: @{ Sha; Short; Message; Date }.
function Get-RemoteHead($cfg) {
  $c = Get-GitHubJson "https://api.github.com/repos/$($cfg.updates.repo)/commits/$($cfg.updates.branch)"
  @{ Sha = $c.sha; Short = $c.sha.Substring(0, 7); Message = ($c.commit.message -split "`n")[0]; Date = ([datetime]$c.commit.committer.date).ToLocalTime() }
}

# Commits between two shas, newest first (for "what is new").
function Get-RemoteChanges($cfg, [string]$fromSha) {
  if (-not $fromSha) { return @() }
  try {
    $cmp = Get-GitHubJson "https://api.github.com/repos/$($cfg.updates.repo)/compare/$fromSha...$($cfg.updates.branch)"
    @($cmp.commits | ForEach-Object { '{0}  {1}' -f $_.sha.Substring(0, 7), ($_.commit.message -split "`n")[0] }) | Select-Object -Last 30
  } catch { @() }
}

function Test-Git { [bool](Get-Command git -ErrorAction SilentlyContinue) }

# The commit the local source tree is at ('' if it is not a git checkout).
function Get-LocalHead($cfg) {
  if (-not $cfg.paths.source -or -not (Test-Git)) { return '' }
  try { (& git -C $cfg.paths.source rev-parse HEAD 2>$null).Trim() } catch { '' }
}

# Updates the launcher's files in place. Inside a git checkout that is the source tree: nothing here (the engine
# update pulls them). Otherwise each file is fetched at the branch's newest commit and replaced only when all
# arrived. Returns a line for the user.
function Get-RawText($cfg, [string]$ref, [string]$path) {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $url = "https://raw.githubusercontent.com/$($cfg.updates.repo)/$ref/" + ($path -replace ' ', '%20')
  (Invoke-WebRequest -Uri $url -UseBasicParsing -Headers @{ 'User-Agent' = 'VIctoryLauncher'; 'Cache-Control' = 'no-cache' } -TimeoutSec 20).Content
}

# The launcher version published on the branch, and the changelog's entries newer than this one:
# @{ Version; Newer (bool); Notes }.
function Get-LauncherRelease($cfg) {
  $v = (Get-RawText $cfg $cfg.updates.branch 'launcher/VERSION').Trim()
  $notes = ''
  try {
    $log = Get-RawText $cfg $cfg.updates.branch 'launcher/CHANGELOG.md'
    # Entries are "## <version> ..." blocks, newest first: keep those newer than ours.
    $keep = New-Object System.Collections.Generic.List[string]; $take = $false
    foreach ($line in ($log -split "`n")) {
      if ($line -match '^##\s+(\d+\.\d+\.\d+)') { $take = ([version]$Matches[1]) -gt ([version]$script:LauncherVersion) }
      if ($take) { $keep.Add($line.TrimEnd()) }
    }
    $notes = ($keep -join "`r`n").Trim()
  } catch {}
  @{ Version = $v; Newer = ([version]$v -gt [version]$script:LauncherVersion); Notes = $notes }
}

function Update-LauncherFiles($cfg) {
  $here = Split-Path $PSScriptRoot -Parent
  if ($cfg.paths.source -and $here.StartsWith($cfg.paths.source, [StringComparison]::OrdinalIgnoreCase)) {
    return 'The launcher lives in your source tree: "Update engine" pulls its files too.'
  }
  $head = Get-RemoteHead $cfg
  $tmp = Join-Path $env:TEMP "victory-launcher-$($head.Short)"
  New-Item -ItemType Directory -Force $tmp | Out-Null
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  # The file list of the version being installed (a newer launcher may have more files).
  $list = $script:LauncherFiles
  try {
    $remote = @((Get-RawText $cfg $head.Sha 'launcher/files.txt') -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
    if ($remote.Count -ge 5 -and -not ($remote | Where-Object { $_ -match '\.\.|^[\\/]|:' })) { $list = $remote }
  } catch {}
  $script:LauncherFiles = $list
  foreach ($f in $script:LauncherFiles) {
    $dest = Join-Path $tmp $f
    New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
    $url = "https://raw.githubusercontent.com/$($cfg.updates.repo)/$($head.Sha)/launcher/" + ($f -replace ' ', '%20')
    Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing -Headers @{ 'User-Agent' = 'VIctoryLauncher' } -TimeoutSec 30
  }
  # The main script last: a copy cut short (a file in use, an antivirus) leaves the old main script with
  # what it knows, never a new one that loads a helper that is not there.
  foreach ($f in @($script:LauncherFiles | Where-Object { $_ -ne 'VIctoryLauncher.ps1' }) + @('VIctoryLauncher.ps1')) {
    if (-not (Test-Path -LiteralPath (Join-Path $tmp $f))) { continue }
    $dest = Join-Path $here $f
    New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
    Copy-Item -LiteralPath (Join-Path $tmp $f) -Destination $dest -Force
  }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  "Launcher updated to $($head.Short). Restart it to use the new version."
}

# Starts the engine update in a process of its own (pull, build, install, keep the previous exe).
# Returns @{ Process; Log }.
function Start-EngineUpdate($cfg, [switch]$NoPull) {
  $log = Join-Path $script:AppHome "build-$(Get-Date -Format yyyyMMdd-HHmmss).log"
  $script = Join-Path $PSScriptRoot 'Build-Engine.ps1'
  $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $script), '-Source', ('"{0}"' -f $cfg.paths.source),
         '-Engine', ('"{0}"' -f $cfg.paths.engine), '-BuildProfile', $cfg.updates.profile, '-Branch', $cfg.updates.branch)
  if ($NoPull) { $a += '-NoPull' }
  $p = Start-Process -FilePath 'powershell.exe' -ArgumentList $a -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
  @{ Process = $p; Log = $log; Offset = 0L }
}

# Puts the previous engine back (the one kept by the last update).
function Restore-PreviousEngine($cfg) {
  $prev = Join-Path (Split-Path $cfg.paths.engine) 'victory-prev.exe'
  if (-not (Test-Path -LiteralPath $prev)) { return 'No previous engine is kept yet.' }
  $broken = Join-Path (Split-Path $cfg.paths.engine) 'victory-rolled-back.exe'
  Copy-Item -LiteralPath $cfg.paths.engine -Destination $broken -Force
  Copy-Item -LiteralPath $prev -Destination $cfg.paths.engine -Force
  "Previous engine restored (the replaced one is kept as victory-rolled-back.exe)."
}

# A fresh install has no source tree: a git clone of the repository into the launcher's own folder, in a
# process of its own (it takes a minute or two). Sets the source path, and an engine path beside it if none
# is set, so that "Update and build engine" works next. Returns @{ Process; Log; Dest }.
function Start-SourceClone($cfg) {
  if (-not (Test-Git)) { throw 'git is not installed. Get it from https://git-scm.com and start the launcher again.' }
  $dest = Join-Path $script:AppHome 'source'
  if (Test-Path -LiteralPath (Join-Path $dest '.git')) { throw "There is already a source tree at $dest (set it on the Paths page)." }
  $log = Join-Path $script:AppHome "clone-$(Get-Date -Format yyyyMMdd-HHmmss).log"
  $url = "https://github.com/$($cfg.updates.repo).git"
  $a = @('clone', '--progress', '--branch', $cfg.updates.branch, $url, ('"{0}"' -f $dest))
  $p = Start-Process -FilePath 'git' -ArgumentList $a -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
  @{ Process = $p; Log = "$log.err"; Offset = 0L; Dest = $dest; Clone = $true }
}
