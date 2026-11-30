# VIctory Launcher

**Made by Real_Xaros.** A window for starting Xbox Series games under VIctory on a low-end PC: measured presets,
every switch explained, live fps while you play, a log for every session, one-click reports, and updates
built from public source.

![Play page](docs/play.png)

## Install (one line)

Open **PowerShell** (Start menu, type `powershell`) and paste:

```powershell
irm https://raw.githubusercontent.com/real69xaros/victory-lowend-guide/main/launcher/install.ps1 | iex
```

That copies the launcher's scripts to `%LOCALAPPDATA%\VIctoryLauncher\app`, puts **VIctory Launcher** on
your Desktop and in the Start Menu, and starts it. No administrator rights, no programs downloaded: only
the text files you can read in [this folder](.). Run the same line again to update.

Downloaded the repository as a zip instead? Double-click **`Install.cmd`** in this folder (same result), or
**`Launch VIctory.cmd`** to run it from where it is without installing.

**Uninstall:** Start Menu > "Uninstall VIctory Launcher", or the **Uninstall launcher** button on the Updates page.
It removes the shortcuts and `%LOCALAPPDATA%\VIctoryLauncher`. Never delete `powershell.exe`: it is part of Windows
(the shortcuts start the launcher with it).

### First start

1. **Paths** page: point it at your game (`game_scarlett_master.exe`, build 1.0.2.1 from your own console)
   and the engine (`victory.exe`). It finds them on its own if they are in the usual places.
2. No engine (`victory.exe`) yet? Press **Set up my PC** (Play page). It installs Git, Rust and the Visual
   Studio C++ build tools through Windows' installer if they are missing (Windows asks for approval once),
   gets the source and builds the engine, in a window of its own: about 10 GB and 20-40 minutes. Nothing
   prebuilt is downloaded; the engine is compiled on your PC.
3. **Play** page: press **Pre-build shaders** once (about 5-15 minutes, in a window of its own). It translates every
   shader into the cache first, so your first sessions do not stall. Needed again only after an engine update
   that changes the shader translator.
4. **Play** page: keep the **Auto** preset (it picks settings for your graphics card, CPU and RAM) and press **PLAY**.

**Nothing to install.** It is Windows PowerShell 5.1 and WPF, which every Windows 10/11 PC has. It is all
readable source: no executable is shipped. The one file it fetches is Microsoft's own DirectX 12 runtime
(`D3D12Core.dll` from Microsoft's NuGet package, put in `engine\D3D12\`, used only with Microsoft's valid signature).

## Session reports

After each play the launcher sends a short report to the developer's Discord channel: your PC's parts (CPU,
graphics card, RAM), your settings, the fps and where the frame time went, and the last 3,000 lines of the game's
log. Your Windows user name and your folders are removed; a random id (made on your PC) tells your reports apart.
It is how the next optimizations are found. Turn it off on the **Logs** page ("Send a report after each play").

## Start it (without installing)

Double-click **`Launch VIctory.cmd`**. On the first start it looks for your game, the engine
(`victory.exe`), the saves and the shader cache in the usual places (`C:\vi`, `%USERPROFILE%\code`, beside
this repository). Anything it cannot find, set on the **Paths** page.

You need your own copy of the game (build 1.0.2.1, from your own console). Nothing of the game is in
this project.

## Pages

| Page | What it does |
|---|---|
| **Play** | Presets, the Play and Stop buttons, live fps / frame time / VRAM with a graph, problems seen in the log (device lost, crashes), the last session's result, the keyboard keys. |
| **Graphics** | Console profile, output resolution, sharpening, dehaze, texture levels / budget / keep time, frame generation. Each with what it measured. |
| **Performance** | The CPU-side switches: frames behind the queue, frames in line, descriptor threads, upload buffer reuse, and the older measured wins. Turn the newest off (or pick **Safe**) if you see flicker or crashes. |
| **Advanced** | Any `VICTORY_*` switch as an override (an empty value removes it), a searchable list of known switches with descriptions, the exact environment the next start uses, export / import of settings, log detail. |
| **Logs & sessions** | Every start: when, preset, median fps, result. The log with a filter (errors, fps lines), and **Make report**: a zip on your Desktop with the log's end, the settings and a system summary, your user name removed from every path. |
| **Updates** | Checks GitHub for new commits (on start, if you want), shows what is new, pulls and **builds the engine from source** (the old one is kept as `victory-prev.exe`; **Use previous engine** puts it back), updates the launcher's own files. |
| **Tools** | System check (RAM, GPU and driver, Windows GPU scheduling, disk, power plan), the apps using the most memory, folder sizes, save backups (zip in Documents), quick links to the folders. |
| **Paths** | Game, engine, source tree, saves, shader cache, logs; sessions kept; minimize while playing. |

## Presets

| Preset | For |
|---|---|
| **Fast** | Recommended: every change that measured faster on an RTX 3050 Laptop 4 GB (~120 ms a frame walking). |
| **Low VRAM** | 960x540 output, mip drop 4, 1,280 MB textures: for 4 GB cards that run out. |
| **Quality** | 1080p output with the Fast speed settings: sharper, a little slower. |
| **Safe** | Fast without the newest frame and thread changes: if you see flicker or crashes. |
| **Custom** | Whatever you set on the other pages. |

The numbers behind each setting are in [`laptop/docs/TRICKS.md`](../laptop/docs/TRICKS.md).

## Where things go

- Settings: `%LOCALAPPDATA%\VIctoryLauncher\settings.json`
- Session logs: `%LOCALAPPDATA%\VIctoryLauncher\logs\session-<date>-<preset>\` (`log.txt`, `session.json`, `summary.json`)
- The launcher's own log: `%LOCALAPPDATA%\VIctoryLauncher\launcher.log`
- Engine builds: `%LOCALAPPDATA%\VIctoryLauncher\target` (cargo's build folder)

## Building the engine from the launcher

**Update and build engine** needs [git](https://git-scm.com), [Rust](https://rustup.rs) and the Visual Studio
C++ build tools ("Desktop development with C++"), and the **source tree** path pointing at a git checkout of
this repository. The first build takes 10-20 minutes and about 3 GB; later ones about a minute. If your
source tree has local changes, the pull is skipped and what is there is built.

## For developers

`VIctoryLauncher.ps1 -Snapshot <folder>` renders every page to a PNG and exits (used for the pictures here).
`-NoUpdateCheck` skips the check at start.
