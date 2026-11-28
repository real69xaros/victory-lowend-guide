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
