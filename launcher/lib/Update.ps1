# Updates from GitHub: the launcher's own files, and the engine: built from source ("Update and build
# engine"), or the repository's latest release, checked against its SHA256 sums. The repository and branch are
# set on the Updates page.

$script:LauncherVersion = (Get-Content -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) 'VERSION') -ErrorAction SilentlyContinue | Select-Object -First 1)
if (-not $script:LauncherVersion) { $script:LauncherVersion = '1.2.0' }
$script:LauncherVersion = $script:LauncherVersion.Trim()
$script:LauncherFiles = @('VIctoryLauncher.ps1', 'Launch VIctory.cmd', 'Install.cmd', 'install.ps1', 'README.md', 'VERSION', 'CHANGELOG.md', 'files.txt', 'ui/Main.xaml',
  'lib/Switches.ps1', 'lib/Config.ps1', 'lib/Engine.ps1', 'lib/Update.ps1', 'lib/System.ps1', 'lib/Build-Engine.ps1', 'lib/Setup-PC.ps1',
  'lib/Prebuild-Shaders.ps1', 'lib/Agility.ps1', 'lib/Uninstall.ps1', 'data/rt_off_hashes.txt', 'data/game-files-1.0.2.1.txt')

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

# Git's name for a file's contents ("blob <length>\0<bytes>", SHA-1): what the repository's tree lists for it.
function Get-GitBlobSha([string]$path) {
  $bytes = [IO.File]::ReadAllBytes($path)
  $head = [Text.Encoding]::ASCII.GetBytes("blob $($bytes.Length)`0")
  $sha = [Security.Cryptography.SHA1]::Create()
  try {
    [void]$sha.TransformBlock($head, 0, $head.Length, $null, 0)
    [void]$sha.TransformFinalBlock($bytes, 0, $bytes.Length)
    -join ($sha.Hash | ForEach-Object { $_.ToString('x2') })
  } finally { $sha.Dispose() }
}

# Downloads `urls` (url -> file) all at once; throws if any fails.
function Save-Urls([hashtable]$urls) {
  Add-Type -AssemblyName System.Net.Http
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $client = New-Object System.Net.Http.HttpClient
  $client.Timeout = [TimeSpan]::FromSeconds(60)
  [void]$client.DefaultRequestHeaders.TryAddWithoutValidation('User-Agent', 'VIctoryLauncher')
  try {
    $tasks = @{}
    foreach ($u in $urls.Keys) { $tasks[$u] = $client.GetByteArrayAsync($u) }
    [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($tasks.Values))
    foreach ($u in $urls.Keys) {
      $dest = $urls[$u]; New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
      [IO.File]::WriteAllBytes($dest, $tasks[$u].Result)
    }
  } finally { $client.Dispose() }
}

# Updates the launcher's files in place. Inside a git checkout that is the source tree: nothing here (the engine
# update pulls them). Otherwise only the files that differ from the branch's newest commit (by git's own file
# hashes, from one listing of the repository's tree) are fetched, all at once, and replaced only when all
# arrived; the main script last. Returns a line for the user (with how many files changed).
function Update-LauncherFiles($cfg) {
  $here = Split-Path $PSScriptRoot -Parent
  if ($cfg.paths.source -and $here.StartsWith($cfg.paths.source, [StringComparison]::OrdinalIgnoreCase)) {
    return 'The launcher lives in your source tree: "Update engine" pulls its files too.'
  }
  $head = Get-RemoteHead $cfg
  $tmp = Join-Path $env:TEMP "victory-launcher-$($head.Short)"
  New-Item -ItemType Directory -Force $tmp | Out-Null
  # The file list of the version being installed (a newer launcher may have more files).
  $list = $script:LauncherFiles
  try {
    $remote = @((Get-RawText $cfg $head.Sha 'launcher/files.txt') -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
    if ($remote.Count -ge 5 -and -not ($remote | Where-Object { $_ -match '\.\.|^[\\/]|:' })) { $list = $remote }
  } catch {}
  $script:LauncherFiles = $list
  # git's hashes of the files at that commit; without them every file is fetched, as before.
  $known = @{}
  try {
    $tree = Get-GitHubJson "https://api.github.com/repos/$($cfg.updates.repo)/git/trees/$($head.Sha)?recursive=1"
    foreach ($t in $tree.tree) { if ($t.type -eq 'blob' -and $t.path.StartsWith('launcher/')) { $known[$t.path.Substring(9)] = $t.sha } }
  } catch {}
  $urls = @{}
  foreach ($f in $script:LauncherFiles) {
    $mine = Join-Path $here $f
    if ($known.ContainsKey($f) -and (Test-Path -LiteralPath $mine) -and (Get-GitBlobSha $mine) -eq $known[$f]) { continue }
    $urls["https://raw.githubusercontent.com/$($cfg.updates.repo)/$($head.Sha)/launcher/" + ($f -replace ' ', '%20')] = (Join-Path $tmp $f)
  }
  if ($urls.Count -eq 0) { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue; return "The launcher files are already those of $($head.Short)." }
  Save-Urls $urls
  # The main script last: a copy cut short (a file in use, an antivirus) leaves the old main script with
  # what it knows, never a new one that loads a helper that is not there.
  foreach ($f in @($script:LauncherFiles | Where-Object { $_ -ne 'VIctoryLauncher.ps1' }) + @('VIctoryLauncher.ps1')) {
    if (-not (Test-Path -LiteralPath (Join-Path $tmp $f))) { continue }
    $dest = Join-Path $here $f
    New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
    Copy-Item -LiteralPath (Join-Path $tmp $f) -Destination $dest -Force
  }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  "Launcher updated to $($head.Short) ($($urls.Count) of $(@($script:LauncherFiles).Count) files changed). Restart it to use the new version."
}

# The newest release of the repository with a ready-made engine: @{ Tag; Name; Published; Zip; Sums; MB } or $null.
function Get-EngineRelease($cfg) {
  $r = Get-GitHubJson "https://api.github.com/repos/$($cfg.updates.repo)/releases/latest"
  $zip = @($r.assets | Where-Object { $_.name -eq 'victory-lowvram-windows-x64.zip' })[0]
  $sums = @($r.assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' })[0]
  if (-not $zip -or -not $sums) { return $null }
  @{ Tag = $r.tag_name; Name = $r.name; Published = ([datetime]$r.published_at).ToLocalTime(); Zip = $zip.browser_download_url
     Sums = $sums.browser_download_url; MB = [Math]::Round($zip.size / 1MB, 1) }
}

# Whether release `rel` should replace the engine: there is one, it is not one this PC builds (an engine under
# the source tree is left to "Update and build engine"), the last installed release is another one, and the
# engine file is older than the release.
function Test-EngineReleaseNewer($cfg, $rel) {
  if (-not $rel) { return $false }
  $exe = "$($cfg.paths.engine)"
  # No engine yet (a fresh install without the build tools): the release is the way to one.
  if (-not $exe -or -not (Test-Path -LiteralPath $exe)) { return $true }
  if ($cfg.paths.source -and $exe.StartsWith($cfg.paths.source, [StringComparison]::OrdinalIgnoreCase)) { return $false }
  # Installed from a release by the launcher: any other release is newer (releases follow each other within
  # the hour). Otherwise (an engine downloaded by hand) the file's date decides.
  if ($cfg.updates.engineRelease) { return $cfg.updates.engineRelease -ne $rel.Tag }
  (Get-Item -LiteralPath $exe).LastWriteTime -lt $rel.Published.AddHours(-1)
}

# Downloads release `rel`'s engine zip and its SHA256SUMS.txt, checks the zip and the executable in it against
# the sums, and puts it in place of the engine (the one replaced kept as victory-prev.exe). Never while the
# game runs. Returns a line for the user.
function Install-EngineRelease($cfg, $rel) {
  if (Get-Process victory -ErrorAction SilentlyContinue) { throw 'the game is running: close it first' }
  $exe = "$($cfg.paths.engine)"
  # No engine path yet: the launcher's own folder.
  if (-not $exe) { $exe = Join-Path $env:LOCALAPPDATA 'VIctoryLauncher\engine\victory.exe'; $cfg.paths.engine = $exe }
  $tmp = Join-Path $env:TEMP "victory-engine-$($rel.Tag)"
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force $tmp | Out-Null
  try {
    $zip = Join-Path $tmp 'engine.zip'; $sums = Join-Path $tmp 'SHA256SUMS.txt'
    Save-Urls @{ $rel.Zip = $zip; $rel.Sums = $sums }
    $want = @{}
    foreach ($line in (Get-Content -LiteralPath $sums)) { if ($line -match '^([0-9a-fA-F]{64})\s+\*?(\S+)$') { $want[$Matches[2]] = $Matches[1].ToLower() } }
    $got = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
    if ($want['victory-lowvram-windows-x64.zip'] -ne $got) { throw 'the download does not match the release''s SHA256SUMS.txt: not installed' }
    Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'x') -Force
    $new = Join-Path $tmp 'x\victory.exe'
    if (-not (Test-Path -LiteralPath $new) -or $want['victory.exe'] -ne (Get-FileHash -LiteralPath $new -Algorithm SHA256).Hash.ToLower()) {
      throw 'victory.exe in the download does not match SHA256SUMS.txt: not installed'
    }
    New-Item -ItemType Directory -Force (Split-Path $exe) | Out-Null
    if (Test-Path -LiteralPath $exe) { Copy-Item -LiteralPath $exe -Destination (Join-Path (Split-Path $exe) 'victory-prev.exe') -Force }
    Copy-Item -LiteralPath $new -Destination $exe -Force
    $cfg.updates.engineRelease = $rel.Tag
    "Engine updated to the release '$($rel.Name)' ($($rel.MB) MB, checked against its SHA256 sums; the previous engine is kept: Use previous engine)."
  } finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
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
