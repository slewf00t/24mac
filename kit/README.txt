24mac: NHL 24 on Apple Silicon Macs
=========================================

24mac turns YOUR OWN copy of NHL 24 for PS4 into a Mac app. It contains no game files: only the
recompiler (PS4Recomp, https://github.com/wie-project/PS4Recomp, with NHL 24 fixes) and scripts.
No Homebrew or Terminal needed, and nothing is downloaded.

What works: menus, full games with goals, celebrations and replays, around 60 fps at 1080p.

New in 26.12.27 r2: a Low memory mode setting (Settings, Main; "Auto" turns it on only on 8 GB Macs), and the FPS HUD
also shows graphics time, memory and heat.
New in 26.12.27 r1: a newer version of the engine (PS4Recomp), with quicker frames and less processor work, so the Mac runs cooler. Play Now picks a random NHL opponent. The first start after updating rebuilds the game (about 10 minutes) and then shows "preparing shaders" once.
New in 26.12.20 r1: the Immersive 3rd Person camera (you turn the view yourself with X and B), a 2nd Camera Toggle, a Frostbite tab in Settings, and a Version menu in the 24mac window to go back to an older version or delete old ones. Earlier: camera options, instant settings and graphics presets. Normal is the game as before; Balanced (810p) and Lofi (720p) trade looks
for fps on slower Macs (both beta); Custom keeps your own setups, with names. All settings can be opened before the
game starts, "Frostbite Settings" shows the settings inside the game's engine, and there are new options for
game resolution, picture size and frame sync.
New in 26.12.11 r1: Play Now starts with your favorite team's next real NHL game, and the main menu's message
box shows what's new plus today's and tomorrow's NHL games (24mac downloads the NHL's public schedule; setting
"Real NHL schedule", Cmd+, while playing). Metal 4 is no longer marked experimental.
New in 26.12.10 r4: the ice reflects the boards and players again (they were switched off because
they made the ice glow white; the r2 fix removed the cause).
New in 26.12.10 r3: a Sharpening setting (Off/Low/Medium/High, Cmd+, while playing) for a crisper
picture, and a Renderer setting to try Metal 4 (experimental; Metal 3 stays the default).
New in 26.12.10 r2: the ice is no longer dark before the opening faceoff with PS4 Pro mode off;
a Resolution menu in the settings (Cmd+, while playing): 1080p, 1440p, 4K or the window size.
New in 26.12.10 r1: players in Edit Player and other roster screens are textured (they
were a flat lavender shape); 13 graphics shaders there load now. Releases are now named by date.
New in 0.2.7: eight graphics shaders that failed to load (so the game skipped what they draw) load now.

New in 0.2.6: a setting to swap A/B and X/Y for Xbox-style controllers (Cmd+, in the game); saves and
settings now live in the data folder next to 24mac (copied over on first launch).
New in 0.2.5: the crowd wears team jerseys (no more all-black fans); new installs start in English
again and new Franchise saves can be created again (both broke in 0.2.2); a Changelog button in 24mac.
New in 0.2.4: no more white "snow" dots on hair, glass and netting; steadier memory in long
sessions.
New in 0.2.3: no more crash when you quit a game or finish one and go back to the menu; long
sessions no longer run out of memory (no more hang or choppiness after an hour or more); fixed a
freeze on the intermission menu. F12 bug reports (see PLAYING).
Fixed in 0.2.2: team colours on helmets, gloves and skates (they were black).
See KNOWN ISSUES below.

WHAT YOU NEED
-------------
- A Mac with Apple Silicon (M1 or newer) on macOS 26 (Tahoe) or newer.
- About 50 GB free (the game itself is ~40 GB).
- Your own extracted (decrypted) NHL 24 for PS4, CUSA37933, updated to version 1.60 (base game
  and 1.60 update merged into one folder). It's the folder with eboot.bin and sce_sys inside.
  Other versions won't work: setup checks the version.
- Apple's free Command Line Tools (the compiler). If they're missing, setup asks macOS to install
  them: click Install in the window that pops up, wait, then run ./setup.sh again.
  Homebrew is NOT needed (but can be used).


SETUP (ONCE)
------------
1. Unzip the 24mac zip somewhere with space. Keep 24mac.app inside the 24mac folder.
2. Double-click 24mac.app.
   The first time, macOS may say it can't check the app for malware (it isn't from the App
   Store). Click Done, then open System Settings > Privacy & Security, scroll down and click
   "Open Anyway" next to 24mac. You only do this once.
3. Click "Choose Folder..." and pick your NHL 24 game folder (the one with eboot.bin and sce_sys
   inside). It can be anywhere, with any name, even on an external drive. 24mac checks that it is
   version 1.60.
4. If you have Homebrew, you can pick how to build: Homebrew (needs:  brew install go cmake ninja
   freetype ffmpeg) or the Supplied engine (ready-built, in this folder). Without Homebrew,
   24mac uses the supplied engine.
5. Click "Start Setup". It takes about 10 minutes, with a progress bar. If something is missing
   (for example Apple's Command Line Tools), 24mac tells you what to do, then click Try Again.

After setup, keep the game folder where it was: the game reads its files from there. If you move
it or unplug its drive, 24mac says so; plug it back in, or click "Set Up Again..." and choose it.


PLAYING
-------
Open 24mac.app and click "Play".

- Quit the game with Cmd+Q.
- Graphics: choose a preset in 24mac, or press Cmd+, while the game runs (some options need a restart):
    Normal      the game's full look (default)
    Balanced    more fps with a fairly sharp picture: 810p, no crowd or light show, simpler ice (beta)
    Lofi        the most fps, for slower Macs: the same at 720p (beta)
    Custom      three setups of your own: change any option under Graphics and it is kept; Save As... names it
  About 30 fps in cutscenes is normal.
- To change settings before the game starts, click "All Settings, Then Play..." in 24mac.
- Frostbite Settings (in 24mac) lists the settings inside the game's engine, to look at only. The values come
  from your own game: play for a few minutes, then open it.
- Language: the game uses your Mac's language (English if the game doesn't have it). To pick
  another, press Cmd+, while the game runs, choose the Language, then quit and start it again.
- Controllers (DualShock 4, DualSense, Xbox, 8BitDo...) work over Bluetooth or USB.
- Keyboard: Space = Cross, Esc = Options, F/T/G = Square/Triangle/Circle, WASD = left stick,
  arrows = right stick, 1-4 = D-pad, Q/E = L1/R1.
- The first games stutter a little while shaders are prepared; it gets smoother as you play.
- Saves, settings and game data are in data/ inside this folder (data/saves/ for the saves). The first
  launch copies them from the old place, ~/Library/Application Support/PS4Recomp/, and leaves that copy alone.
- If the picture freezes for more than 10 seconds, 24mac closes the game automatically so the
  Mac doesn't lock up. Every session is logged (click "Open Logs Folder" in 24mac).
- Found a bug? Press F12 (or Cmd+P) in the game right when it happens: you hear a beep, and
  24mac saves a screenshot and marks that moment in the log. After playing, click "Make Report Zip"
  in 24mac: it packs your newest log and those screenshots into a zip (your Mac user name is taken
  out of the file paths) and shows it in Finder. Send the zip on Discord with a few words about what
  happened. 24mac itself never sends anything. Zips and screenshots are in the reports folder.



KNOWN ISSUES
------------
What we know is wrong, roughly in the order we plan to work on it. F12 reports of these help.
1. When the name/score banner fades out it can leave a solid blue rectangle for a moment.
2. The glass behind the players reflects too white.
3. The netting above the glass is too bright, with wavy bands.
4. Striped ice in goal replays; replay close-ups look a bit off. Some motion blur/trailing.
5. Some faces can look dark.
6. Rare crashes or freezes can still happen: please send an F12 report zip.


UPDATING
--------
24mac updates itself: when a new version is out, a blue banner appears in the app (or click
Check for Updates under Play). Click Update Now: it downloads the update from the 24mac GitHub page,
checks that it is genuine (checksum and signature), installs it and restarts. The banner says which
kind of update it is:
- App update only: just the 24mac app changed. Nothing is rebuilt.
- Engine/graphics changes: 24mac rebuilds the game afterwards (usually about a minute, because setup
  keeps its build files: about 8 GB in the build folder).
Your game folder and saves are never touched. The game folder 24mac uses is shown under Play.
Coming from 0.1 (no updater yet): unzip the new version, open its 24mac.app, choose your game folder
and run setup once (about 10 minutes). Your saves come along: the first launch copies them into data/.


TERMINAL (OPTIONAL)
-------------------
Everything the app does also works from Terminal, in the 24mac folder:
    ./setup.sh [--supplied | --homebrew] /path/to/your/game/folder
    ./play.sh            (or double-click "Play 24mac.command")
If macOS blocks the scripts:  xattr -dr com.apple.quarantine .


WHAT'S INSIDE
-------------
24mac.app                 the app: setup and Play button (it runs setup.sh and play.sh)
setup.sh                  one-time setup: checks, then recompiles your game into eboot.app
play.sh                   starts the game (version check, freeze guard, logs, F12 reports)
Play 24mac.command        double-click launcher (Terminal alternative to the app)
engine/                   the ready-built recompiler: ps4-recomp (PS4Recomp with the NHL 24 fixes),
                          ninja, and static FreeType 2.15.0 and FFmpeg 9.1 libraries it links in
source/                   the source code of everything in engine/ and the licenses:
  PS4Recomp-nhl24-source.tar.xz   PS4Recomp 67e3bc3 with the NHL 24 fixes applied (GPL-2.0)
  ps4recomp-nhl24.patch           the NHL 24 fixes alone, as a diff against PS4Recomp 67e3bc3
  ffmpeg-9.1.tar.xz, freetype-2.15.0.tar.xz, ninja-1.13.2.tar.gz   unmodified upstream sources
  BUILDING.txt                    how engine/ was built from these
  app/                            24mac.app's source (main.swift) and build-app.sh
  LICENSES/
After setup: eboot.app (your recompiled game), logs/, reports/ (F12 screenshots and report zips).
Don't share eboot.app: it is built from the game's own code.


LEGAL
-----
24mac is a free, unofficial fan project. It is not affiliated with, endorsed by or sponsored by
Electronic Arts, the NHL, the NHLPA, Sony Interactive Entertainment or Apple. NHL 24 and the other
names mentioned are trademarks of their owners and are used here only to say what 24mac works with.
24mac contains no game code, game data or game artwork: you need your own legally obtained copy of
NHL 24 for PS4. Don't share eboot.app or anything from your game folder.
The 24mac icon is original artwork.
PS4Recomp is GPL-2.0; the full source of everything in engine/ is in source/ (see above).
