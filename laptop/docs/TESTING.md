# How to test, and what still needs testing

## The method
1. One change at a time against a **control run on the same day** (scenes and caches differ between days and after a reboot;
   the first run after a restart is slower).
2. 12 minutes per run (`scripts/victory-test.ps1 -Seconds 720`), scripted Enter presses through the menus, frame captures at
   fixed frames (`VICTORY_CAPTURE_FRAMES`), the diagnostics build (`--profile diag --features diagnostics`).
3. Read with `bash scripts/report.sh CONTROL TEST`: gameplay = mean of the last 40 frame lines; cutscene = frames over 200 ms
   in the first 6 minutes; also the texture queue, card memory against budget, free RAM, warnings.
4. Look at the screenshots of both runs at the same frame number: a faster run with missing objects is a loss.
5. **Never compile or run anything heavy during a measured run**: it ruined two of ours.
6. A change of `crates/victory-shader` or of `NAN_SCRUB` / `WAVE_WIDE_ONLY` needs a new shader pre-build into its own cache folder.
7. Keep a copy of your save for tests; never test on the save you play.

## Reproduce the LowVRAM comparison

Run from the repository root in PowerShell. Use the same save and warm cache as seeds and make separate copies for each run. In this example, the three test directories under the output directory must be new.

```powershell
$root = (Get-Location).Path
$build = 'C:\vi\victory-build-dath9'
$cacheSeed = 'C:\vi\victory-cache-dath2'
$saveSeed = 'C:\vi\victory-data-dath'
$game = 'D:\Games\xbox-dump\game_scarlett_master.exe'
$out = 'C:\vi\lowvram-comparison'

foreach ($case in 'lowest', 'lowvram', 'release') {
    $profile = if ($case -eq 'release') { 'release' } else { 'diag' }
    $sample = Join-Path $out $case
    New-Item -ItemType Directory -Path $sample -ErrorAction Stop | Out-Null
    Copy-Item -LiteralPath $cacheSeed -Destination "$sample\cache" -Recurse -ErrorAction Stop
    Copy-Item -LiteralPath $saveSeed -Destination "$sample\data" -Recurse -ErrorAction Stop

    $settings = @{}
    foreach ($line in Get-Content .\laptop\scripts\beast-env.txt) {
        if ($line -match '^(VICTORY_[A-Z0-9_]+)=(.*)$') { $settings[$Matches[1]] = $Matches[2] }
    }
    $settings.VICTORY_DISPLAY_MODE = '960x540'
    $settings.VICTORY_TEXTURE_DROP_MIPS = '4'
    $settings.VICTORY_TEXTURE_BUDGET_MB = if ($case -eq 'lowest') { '1536' } else { '1280' }
    $settings.VICTORY_SKIP_PIPELINES = (Get-Content .\scripts\rt_off_hashes.txt -Raw).Trim() +
        ',6f225b641c5b0708,5dc3b25986622949'
    $settings.VICTORY_CACHE_DIR = "$sample\cache"
    $settings.VICTORY_DATA_DIR = "$sample\data"
    $settings.VICTORY_LOG = 'info'

    Get-ChildItem Env:VICTORY_* | ForEach-Object { Remove-Item "Env:$($_.Name)" }
    .\laptop\scripts\victory-test.ps1 -Name $case -Seconds 480 `
        -Exe "$build\$profile\victory.exe" -Game $game -RunsDir $out `
        -Env $settings -Extra @('--console', 'series-s') -WorkDir $root
}
```

Inspect each run's `memory.csv` for late process dedicated and shared memory. Use the diagnostic `log.txt` and frame-2,700 captures for the local-budget, stall and image-quality comparisons. The release profile supports the same scripted input and skip list. Compare late gameplay and shared memory with diagnostics and capture the scene separately if you need a release image comparison. Keep HAGS and other Windows settings fixed across all runs. [Measured results](../results/runs.md#lowvram-and-release).

## Wanted: reports from other machines
Post the commit, GPU + VRAM, CPU, RAM, Windows build, the switches, and `report.sh` output.
- **6 GB and 8 GB cards**: `-Fast` with `DROP_MIPS` 2 / 1 / 0 and `TEXTURE_BUDGET_MB` 1536 / 2048 / 3072.
- **AMD cards**: nothing here was tested on AMD (wave64 behaves differently; volumetrics may not need skipping).
- **RTX 40/50**: hardware GPU scheduling on vs off; DLSS-G frame generation in the trustno1 tree.
- **Desktop vs Optimus laptop**: the GPU scheduling loss may be laptop-only.
- **32 GB RAM** with a 4 GB card: do edupode's / felicienradio's builds fit then?

## Wanted: scenes we did not cover
- **Outdoors, driving, running**: our walking test (`scripts/move.ps1`) stayed in the cell block.
- **Scene cuts in cutscenes**: count frames over 0.9 s (`grep "long frame"` in the log) and the copies in them.
- **Long sessions** (45+ minutes): memory growth, texture backlog.

## Ideas not done yet
- Faster copies at scene loads (pooled / pre-touched upload buffers: KomanderDG88 a01e3d5a26, Marvisak #3443/#3434;
  trustno1's `SOFT_VIEWS=copies`).
- Letting the CPU prepare the next frame while the card draws this one (the real ceiling).
- fxceless #1279 grouped `VirtualProtect` (lost the device in its own tests), GromX0 view-entry recycling, Marvisak #3438 lazy commit.


## Copy batching and texture overlap experiments

Run diagnostic `-Fast -CopyBatch` to group card-buffer copies, state transitions and hash passes. Compare against plain Fast in the same scene and cache state.

Run diagnostic `-Fast -TraceUploadOverlaps` to log when an upload reaches submission after a host write was recorded for the same resource. The warning is rate-limited and appears in `-Report`. It is a clue for flicker because recording order alone does not establish GPU execution order. The diagnostic does not suppress copies.

Use `-Fast -ResidentMips` to enable the experimental resident-mip range. The descriptor rebuild pass combines repeated notifications for a texture address and reads the latest mip range once per pass. A 181-second RTX 3050 Laptop run completed with 4,183 rebuilds and three repeated address notifications coalesced by the last milestone. This check did not establish an FPS gain.
