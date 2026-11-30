# Microsoft's DirectX 12 Agility SDK runtime beside the engine (engine\D3D12\D3D12Core.dll).
# Windows 10's own Direct3D 12 refuses the game's root signatures that index views and samplers straight from
# the heap ("Unsupported bit-flag set"): the pipelines were not made and the game stopped at its first frames.
# The engine asks Windows for this runtime (D3D12SDKVersion 620 in apps/victory/src/main.rs); with the file
# here, Windows uses it instead of its own. It comes from Microsoft's NuGet package and is used only if it
# carries Microsoft's valid signature. It is made sure of before every start and pre-build (Confirm-Agility).
$script:AgilityVersion = '1.620.2'

function Install-Agility([string]$engineDir) {
  $dir = Join-Path $engineDir 'D3D12'
  $dll = Join-Path $dir 'D3D12Core.dll'
  if ((Test-Path -LiteralPath $dll) -and (Get-Item -LiteralPath $dll).VersionInfo.FileVersion -like "$script:AgilityVersion*") { return 'already there' }
  $tmp = Join-Path $env:TEMP "victory-agility-$(Get-Random)"
  New-Item -ItemType Directory -Force $tmp | Out-Null
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $pkg = Join-Path $tmp 'agility.zip'
    $url = "https://api.nuget.org/v3-flatcontainer/microsoft.direct3d.d3d12/$script:AgilityVersion/microsoft.direct3d.d3d12.$script:AgilityVersion.nupkg"
    Invoke-WebRequest -Uri $url -OutFile $pkg -UseBasicParsing -TimeoutSec 120
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($pkg)
    try {
      $entry = $zip.Entries | Where-Object { $_.FullName -ieq 'build/native/bin/x64/D3D12Core.dll' } | Select-Object -First 1
      if (-not $entry) { throw 'D3D12Core.dll is not in the package' }
      $got = Join-Path $tmp 'D3D12Core.dll'
      [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $got, $true)
    } finally { $zip.Dispose() }
    $sig = Get-AuthenticodeSignature -LiteralPath $got
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') { throw "not signed by Microsoft ($($sig.Status))" }
    New-Item -ItemType Directory -Force $dir | Out-Null
    Copy-Item -LiteralPath $got -Destination $dll -Force
    "installed DirectX 12 Agility runtime $script:AgilityVersion (Microsoft-signed) in $dir"
  } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

# Whether the engine asks Windows for the Agility runtime (it names D3D12SDKVersion among its exports).
function Test-EngineWantsAgility([string]$engine) {
  if (-not $engine -or -not (Test-Path -LiteralPath $engine)) { return $false }
  $bytes = [IO.File]::ReadAllBytes($engine)
  $text = [Text.Encoding]::ASCII.GetString($bytes)
  $text.Contains("D3D12SDKVersion`0")
}

# Before a start or a pre-build (fetched once, ~40 s):
# - an engine built on 30 Nov evening exports D3D12SDKVersion and does not start without the runtime: it gets it
#   on every Windows;
# - a later engine uses the runtime when it is there and Windows' own otherwise (crates/victory-gpu/src/agility.rs):
#   it gets it on Windows 10, whose own runtime the game's shaders need more than; Windows 11's own serves.
function Confirm-Agility([string]$engine) {
  if (-not $engine -or -not (Test-Path -LiteralPath $engine)) { return 'no engine' }
  if (-not (Test-EngineWantsAgility $engine) -and [Environment]::OSVersion.Version.Build -ge 22000) { return "Windows 11: Windows' own is used" }
  Install-Agility (Split-Path $engine)
}
