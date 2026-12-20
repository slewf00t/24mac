<p align="center"><img src="launcher/icon-source.png" width="160" alt="24mac icon"></p>

# 24mac

**NHL 24 on Apple Silicon Macs, at a stable 60 fps.**

24mac recompiles your own copy of NHL 24 (PS4, CUSA37933, version 1.60) into a native macOS app with
[PS4Recomp](https://github.com/wie-project/PS4Recomp), a static x86-64 → ARM64 recompiler with a Metal GPU backend.
It's a small Mac app that walks you through setup and then starts the game. Nothing is emulated at run time.

What works: menus, full games at 60 fps, franchise mode with saving, gamepads (DualShock, DualSense, Xbox,
8BitDo) over Bluetooth or USB, keyboard controls, English/French.

## NEW: Immersive 3rd Person

**Stop watching the game. Start living it.**

Immersive 3rd Person puts the camera right behind the player you control, and puts **you** in charge of where it
looks. Turn your head up the ice to find the open man, check the play behind you, and keep your eyes on the puck
the whole shift. There is no auto-camera deciding for you. It is full manual vision control, built for Skill Stick
players who want the most immersive way to play NHL 24.

<p align="center"><img src="docs/immersive-3rd-person-controls.jpg" width="760" alt="Immersive 3rd Person controller layout: X or Square looks left, B or Circle looks right, D-pad left and right are the defensive and offensive line changes, and the View button toggles a second camera"></p>

- **Look left, look right.** Hold **X** (Square on PlayStation) to turn left and **B** (Circle) to turn right.
  Let go and you are back behind your player. Adjust the **Distance**, **Field of view** and **Look speed** to taste.
- **Line changes stay at your fingertips.** The D-pad moves them: **left** for the defensive line change,
  **right** for the offensive line change.
- **Lost the puck? 2nd Camera Toggle.** Pick any NHL camera (Classic, Action, Ice, Overhead, Broadcast and more),
  then tap the **View** button (Share on PlayStation, or the touch pad) to jump to it instantly, and tap again to jump back.
- **Menus stay normal.** The new button layout is only used during play.

Turn it on in the game's settings (**Cmd+,**) under **Camera**, and select **Skill Stick** in NHL 24. The Camera tab shows this same
layout. 24mac's window also has a guide, and the **Version** menu lets you go back to an older 24mac any time, so trying
new things never costs you your setup.

<p align="center"><img src="docs/launcher-hohockey.jpg" width="640" alt="The 24mac launcher's holiday banner: Santa with a hockey stick says Ho-Ho-Hockey!"></p>

## Download

Get **24mac-vX.zip** from [Releases](../../releases/latest), unzip it anywhere, and open **24mac.app**.

- First open: macOS will block it because it isn't from the App Store. Go to System Settings > Privacy & Security
  and click **Open Anyway**.
- Point 24mac at your NHL 24 game folder (your own decrypted PS4 dump with the 1.60 update merged; it can be
  anywhere and named anything). Setup takes about 10 minutes and keeps about 8 GB of build files so updates are quick.
- Then press **Play**. Quit the game with ⌘Q; ⌘, opens the settings (language, etc.).

Needs: an Apple Silicon Mac (M1 or newer), macOS 26 or newer, Apple's Command Line Tools (24mac offers to
install them), and about 10 GB of free space next to 24mac.

**No game files are included or downloaded.** You need your own copy of the game.

## Updates

24mac checks this page's latest release when it starts (or click **Check for Updates** under Play). Updates are downloaded only
from this project's releases, checked against a SHA-256 checksum **and** an Ed25519 signature made with a key that
never leaves the maintainer's Mac; anything else is refused. Your game folder and saves are never touched. The banner
says whether an update is app-only (nothing is rebuilt) or changes the engine (the game is rebuilt automatically,
usually about a minute).
The **Changelog** button in 24mac lists what changed in each version.

## Known issues

- Some faces look dark.
- A blue rectangle can flash when the arena banner fades.
- Glass looks white and the netting too bright in some camera angles.
- Replay ice can show stripes.

If you know Metal/MSL or the PS4 GPU (GCN), help with the shaders is very welcome.

## Reporting a bug

When something goes wrong in the game, press **F12** (or **Cmd+P**). You hear a beep: a screenshot is saved and the
moment is marked in the log. Afterwards click **Make Report Zip** in 24mac. It packs the latest log and your F12
screenshots into a zip (your Mac user name is blanked out) and shows it in Finder. Nothing is sent automatically;
send the zip on Discord.

## What's in this repository

| Folder | What |
| --- | --- |
| `launcher/` | 24mac.app (SwiftUI). Build: `./build-app.sh <kit folder>` |
| `kit/` | `setup.sh` (recompiles the game), `play.sh` (starts it), the kit README |
| `patches/` | The NHL 24 fixes on top of PS4Recomp (`git apply` on wie-project/PS4Recomp) |
| `tools/` | The release script and the update-signing tool (the key itself is not here) |

The release zip contains a ready-built PS4Recomp engine and its full source (`source/`), so nothing else is needed.

## Legal

24mac is an unofficial fan project. It is not affiliated with, endorsed by or sponsored by Electronic Arts, the NHL,
the NHLPA, Sony Interactive Entertainment or Apple. All trademarks belong to their owners. No game code, game data
or copyrighted assets are distributed here. PS4Recomp and these changes are under the GPL-2.0 (see LICENSE).
