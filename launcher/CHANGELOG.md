# VIctory Launcher changelog

Newest first. The launcher shows the entries newer than your version when an update is out.

## 1.6.0 (2 Dec 2026)
- **Game files checked:** the launcher compares the game folder with the list of the 1.0.2.1 files (sizes, under a
  second). A file missing or cut short makes a new game stop on the loading screen with no error message; the Play
  page now says so and which file, and session reports carry the result. A copy of another version is named as such.

## 1.5.9 (2 Dec 2026)
- **Outdoors faster:** memory blocks the game writes again and again stay open for 50 ms instead of being guarded and
  opened on every write (`VICTORY_GUARD_HOT`, after cold-project-vi), and the volumetric fog runs at 128 px
  (`VICTORY_LOW_VOLUMETRIC`). On a 4 GB laptop walking outdoors: about 150 ms a frame with the first and 140 with the
  second, instead of 164 (single runs vary by about 15 ms); indoors the same as before. The fog looks a little less hazy; nothing else changes in the picture. Needs an engine from 2 Dec for the
  first one (older engines ignore it).

## 1.5.8 (1 Dec 2026)
- Textures back to 1.5.6's settings (drop mips 2, 1.5 GB on 4 GB cards): with 1.5.7's size cap the picture looked
  darker and coarser in play. The fog cap and the heat haze left out stay. The cap is still a choice
  (`VICTORY_TEXTURE_MAX=512` in the overrides) until a same-view comparison clears it.

## 1.5.7 (1 Dec 2026)
- **Outdoors much better on 4 GB cards:** textures keep their detail up to a size cap (512 on 4 GB cards, 1024 on
  6-11 GB) instead of every texture losing two levels (a 512 texture showed at 128), with a 1 GB texture budget on
  4 GB cards. Outdoors on an RTX 3050 4 GB laptop: 5.1 -> 6.8 fps, fewer stutters (56 -> 43 over 250 ms), 0.5 GB
  less card memory (going outside had crashed the game at 1.2 GB over the card's budget).
- **Less milky picture:** the ray-marched fog is held to the room's light (Dathinel's fix, measured on the same
  laptop), at no cost; the heat-haze pass that smeared behind characters is left out (as cold-project-vi does).
- Needs the new engine, which comes by itself.

## 1.5.6 (1 Dec 2026)
- **Mouse fixed:** the mouse now locks and turns the camera, and F5 works. The capture watched the game's own hidden
  window instead of the one on screen (the engine's), so it never took the mouse. The fixed engine comes by itself.
- A second engine release on the same day is now picked up too.

## 1.5.5 (1 Dec 2026)
- **Everything updates by itself:** the launcher (restarts into the new version), the engine (the latest release, or
  on PCs set up to build, pulled and built when its source has new commits), and the shaders (pre-built after every
  engine update in a minimized window at low priority: seconds when nothing changed). Checked at start and every
  30 minutes while the launcher is open, never during a game. Pressing PLAY stops a pre-build still running (what it
  made is kept). Each step has its own switch on the Updates page.

## 1.5.4 (1 Dec 2026)
- A new install with no engine yet gets one from the latest release (about 4 MB, SHA256-checked) instead of needing
  Set up my PC's build tools first.

## 1.5.3 (1 Dec 2026)
- **The engine updates itself without building:** at start the launcher checks this project's latest GitHub release,
  and when it is newer than your engine downloads it (about 4 MB), checks it against the release's SHA256 sums and
  puts it in place, keeping the old one (Use previous engine). Never while the game runs, and never over an engine
  you build yourself from the source tree. Updates page: **Download latest engine**, and a switch to turn it off.
- **Faster launcher updates:** only the files that changed are downloaded, all at once (about 2 s instead of 20
  downloads one by one), and the launcher restarts into the new version by itself when no game is running.

## 1.5.2 (1 Dec 2026) - test build, please report how the controls feel
- Engine (press **Update and build engine**, or take the engine from the test release):
  - **Keyboard and mouse:** a PC layout (W A S D, Left Shift sprint, Space, F, R, Tab, Q, Left Ctrl, C, V, Esc) and
    the mouse turns the camera with raw movement (no Windows acceleration); left click shoots, right click aims.
    F5 frees and takes the mouse again; it is freed by itself when you switch windows. Not yet: the mouse is not
    freed by itself in the pause menu and map (press F5), and the mouse wheel does nothing yet.
  - **PlayStation controllers** without Steam or DS4Windows: DualShock 4 (also Sony's wireless adapter), DualSense
    and DualSense Edge, over USB or Bluetooth, with rumble. Xbox controllers work as before. With a controller
    connected the keyboard and mouse step aside.
  - Back to the old keys: Settings > overrides `VICTORY_PAD_KEYS=classic`; no mouse capture: `VICTORY_MOUSE_CAPTURE=0`.
  - `VICTORY_TEXTURE_MAX` (texels): a cap on the largest textures only, from Neo (an RX 6600 went from 14.6 to 17.3 fps
    with 1024); off unless set.
- The Play page lists the new keys.
- From KyleS98/VIctory-Neo (and, for the PlayStation pads, FrancescoGelosoEterea/VIscosity), GPL-3.0.

## 1.5.1 (1 Dec 2026)
- The Play page says so when your engine is older than 1 Dec: it misses the speed and crash fixes since then. Most
  slow reports today came from the engine downloaded on 28 Nov (heap pass 141-378 ms a frame where a current build
  takes about 15). Press **Update and build engine**, then **Pre-build shaders**.
- Session reports name the engine's build date.

## 1.5.0 (1 Dec 2026)
- Auto no longer sets 6-11 GB graphics cards to high texture detail (drop mips 1): an 8 GB RX 6600 with 16 GB RAM
  ran Auto at 1.4-2.5 fps, re-making about 2,000 textures and upload buffers every frame while moving, and about
  10 fps with less detail. Drop mips 1 is now only for 12 GB+ cards with 24 GB+ RAM; under 24 GB RAM the texture
  budget is at most 2 GB.
- PCs with 24 GB+ RAM keep texture upload buffers and use them again (fewer long frames while textures stream in).
- Integrated graphics get the lightest settings (they were treated as a 4 GB card).
- The Play page says so when a PC has under 12 GB of RAM (a 7 GB laptop ran out of memory before the world every
  time), and when texture detail is high for the graphics card.

## 1.4.9 (1 Dec 2026)
- The launcher no longer stops at start when one of its files is missing (an update cut short, or an antivirus
  that removed it; a player's stopped without lib\Agility.ps1): it fetches the file again by itself. The installer
  and the self-update know every file, and the self-update replaces the main script last.

## 1.4.8 (1 Dec 2026)
- Session reports work again: they go through the developer's own relay (the old Discord address was switched off
  because it was public). Reports from the last two days that could not be sent go out at the next start.
- Engine (press **Update and build engine**):
  - A long freeze while loading no longer ends the game: the game's own 30-second watchdog is told to stand down
    (from trustno1 / KyleS98).
  - Fixes a crash on Windows 10 (a debug trap left in the game, 0x80000003; from AntoninMichelq's fork).
  - Faster on strong graphics cards: the per-frame descriptor work runs on 4 threads (about 3 ms a frame on the
    test laptop), and buffer refreshes that found nothing written skip their walk (from Steenax6's fork).

## 1.4.7 (1 Dec 2026)
- Less input lag: the presets queue 2 frames ahead instead of 3. Walking measured the same (119 vs 118 ms a
  frame), and what you press reaches the screen about a frame sooner.

## 1.4.6 (1 Dec 2026)
- The Play page points out free speed your PC leaves on the table: hardware-accelerated GPU scheduling on, the
  Balanced power plan, or frame generation on (the players' reports showed these again and again).
- Engine (Update and build engine): the black shore is fixed, the per-frame heap pass does less work for slots that
  did not change, and slot writes skip a lock they do not need.

## 1.4.5 (1 Dec 2026)
- Engine (press **Update and build engine**, then **Pre-build shaders**):
  - No more start crash when a torrent client or antivirus holds a game file open (from cold-project-vi).
  - Fewer stalls in cutscenes: the game's threads take the memory-mapping lock in turn (from AntoninMichelq's fork).
  - Texture read-back buffers are reused instead of made for every read-back (the AMD forks measured 74,000 made
    in a run down to 62).
  - A step of the per-frame heap pass works from what it keeps instead of looking every slot up again.
- After an engine update the launcher offers **Pre-build shaders** right away.
- Session reports: the fps in the world (after loading) is the headline, menus and loading apart; stutters are
  counted in release builds too.

## 1.4.4 (30 Nov 2026)
- Engine: Microsoft's DirectX 12 runtime is now used only when its file is there (and Windows' own otherwise),
  so a missing file can no longer stop the game. Windows 11 keeps its own DirectX; Windows 10 gets Microsoft's
  newer one fetched before PLAY. Press **Update and build engine** once.

## 1.4.3 (30 Nov 2026)
- IMPORTANT fix: an engine built from today's source would not start on any Windows without Microsoft's DirectX 12
  runtime beside it ("The D3D12 SDK version configuration of the host exe is invalid"), and the launcher fetched it
  on Windows 10 only. Now it makes sure of it before every PLAY and pre-build, on every Windows (fetched once,
  about 40 seconds, only kept with Microsoft's signature). Just update the launcher and press PLAY.

## 1.4.2 (30 Nov 2026)
- Session reports also go out when the launcher was closed before the game: the next start sends what was
  missed (sessions of the last two days, at most three).

## 1.4.1 (30 Nov 2026)
- A web address or other text in a path box (for example a GitHub link in Source tree) stopped the launcher on
  every start. Path boxes now only take folders on this PC; anything else is dropped and found again.

## 1.4.0 (30 Nov 2026)
- Windows 10 fixed: the game stopped at its first frames there, because Windows 10's own DirectX 12 does not know
  a feature the game's shaders use. The engine now asks for Microsoft's newer DirectX 12 runtime (the Agility SDK),
  and on Windows 10 the engine build fetches it from Microsoft's package (only used with Microsoft's signature).
  Windows 10 players: press **Update and build engine**, then **Pre-build shaders**. The first world load after
  that is slow once while the graphics driver compiles its pipelines again.
- Uninstall: a Start Menu entry ("Uninstall VIctory Launcher", after reinstalling) and an **Uninstall launcher**
  button on the Updates page. Never delete powershell.exe: it is part of Windows.
- Set up my PC builds the faster release engine too.

## 1.3.9 (30 Nov 2026)
- About 10% more fps: the engine is now built without the diagnostics feature, whose timers cost a tenth of each
  frame (walking 120-126 ms vs 133-141 ms on an RTX 3050 laptop). Press **Update and build engine** once, then
  **Pre-build shaders** (the new build keeps its own shader cache).
- If the launcher ever stops on start, it now says why in a box and in %LOCALAPPDATA%\VIctoryLauncher\crash.log
  (before, the window just never appeared).

## 1.3.8 (30 Nov 2026)
- Session reports: after each play the launcher sends a short report to the developer's Discord channel (your PC's
  parts, your settings, the fps, where the frame time went, and the game log's last lines; your user name and
  folders are left out), to find the next optimizations. On by default; turn it off on the Logs page ("Send a
  report after each play"). The launcher says so once, before the first play.
- Source tree found and fetched on its own: Update and build engine gets the source first when there is none
  (no need to fill in the Source tree path), and the copy Set up my PC made is picked up.

## 1.3.7 (30 Nov 2026)
- Auto on 6 GB and larger cards drops one texture level (it was none): the CPU prepares every texture before the
  card gets it, and on an RTX 4070 SUPER that took the game from 9.7 to about 12 fps. Still sharp. Auto users get
  it when the launcher updates.

## 1.3.6 (30 Nov 2026)
- Pre-build shaders fixed. Until now it only checked the shaders and kept nothing, and the engine's own
  warm-up filed what it made under a key the game never looked up. Now the warm-up opens the graphics card
  as the game does and writes every shader into the game's cache. Press **Update and build engine** once
  (Updates page), then **Pre-build shaders** again.

## 1.3.5 (30 Nov 2026)
- A shader cache folder the game cannot write to (for example inside Program Files, without administrator
  rights) is never saved, so every session translated shaders again and stuttered. The launcher now checks,
  moves the cache to its own folder when needed and says so on the Play page; press Pre-build shaders once.
- The Play page warns when the save folder cannot be written to.

## 1.3.4 (30 Nov 2026)
- New **Auto** preset (the default for new installs): reads your graphics card's memory, CPU threads and RAM
  and picks the settings. 2-3 GB cards get the Low VRAM set; 4 GB cards get Fast (as measured); 6, 8 and 12+ GB
  cards get more of the GPU's work: sharper output (up to 1080p), full-detail textures, larger texture budgets
  (up to 6 GB) and more filtering. CPUs with more threads get more heap-pass threads; under 16 GB of RAM
  textures leave sooner. The Play page shows what it found. Your current preset is kept; pick Auto to use it.
- Paths found on their own: the game is searched for on Desktop, Documents, Downloads, Games folders and each
  drive's top folders; the engine built by Set up my PC is picked up; with no shader cache folder yet, one is
  made under the launcher's own folder.
- Texture budget can be set to 4096 or 6144 MB.

## 1.3.3 (30 Nov 2026)
- Pre-build shaders: one button (Play page and Updates page) translates every shader of the game into the
  shader cache with your saved settings, in a window of its own (30-60 minutes, once). The first sessions
  then no longer stall or show black textures while shaders are translated.

## 1.3.2 (30 Nov 2026)
- Wording: the launcher and docs describe VIctory as a compatibility layer for Xbox Series games in general.

## 1.3.1 (30 Nov 2026)
- About 3% more fps while walking: adjacent copies of game memory are joined into one (presets and -Fast).

## 1.3.0 (30 Nov 2026)
- Black and red faces in cutscenes fixed: the presets let a character's skin bake upload 512 MB of its own
  textures first (it was 64; in the diner cutscene faces were baked from missing textures).
- On-screen stats box: choose full / fps only / off on the Graphics page. With an engine built from this
  version, F1 in the game cycles it.
- The engine now hashes its hot lookups with a faster hash (rebuild the engine on the Updates page).
- Set up my PC: one button (Play page when no engine is found, and the Updates page) installs Git, Rust and
  the Visual Studio C++ build tools through Windows' installer if they are missing, gets the source and
  builds the engine, in a window of its own. Only the game is needed from you.
- The list of ray-traced and volumetric passes the presets leave out ships with the launcher: players
  without a source folder no longer run them (they cost a lot of speed).

## 1.2.0 (30 Nov 2026)
- New versions install themselves when the launcher starts (Updates page: you can turn it off), with a
  Restart button and these notes.
- Presets are re-applied on start, so new optimizations in an update reach you without touching anything
  (Custom settings are left alone).
- The banner also says when the engine has updates, with a button that pulls and builds it.

## 1.1.0 (30 Nov 2026)
- One-line install with Desktop and Start Menu shortcuts; Install.cmd for zip downloads.
- Get source (git clone) on the Updates page for PCs with no engine yet.
- Made by Real_Xaros.

## 1.0.0 (30 Nov 2026)
- First version: presets, Graphics / Performance / Advanced pages, live fps, session logs and reports,
  updates built from source, system check, save backups.
