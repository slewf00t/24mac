<p align="center"><img src="launcher/icon-source.png" width="160" alt="24mac icon"></p>

# 24mac

**NHL 24 on Apple Silicon Macs, at a stable 60 fps.**

24mac recompiles your own copy of NHL 24 (PS4, CUSA37933, version 1.60) into a native macOS app with
[PS4Recomp](https://github.com/wie-project/PS4Recomp), a static x86-64 → ARM64 recompiler with a Metal GPU backend.
It's a small Mac app that walks you through setup and then starts the game. Nothing is emulated at run time.

What works: menus, full games at 60 fps, franchise mode with saving, gamepads (DualShock, DualSense, Xbox,
8BitDo) over Bluetooth or USB, keyboard controls, English/French.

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

## Known issues and what's next

- Far-away fans in the crowd are black; some faces look dark and the ice looks flat at times.
- A blue rectangle can flash when the arena banner fades.
- Glass looks white and the netting too bright in some camera angles.
- Replay ice can show stripes.
- In very long sessions the game sometimes has to retry a memory request (no crash, just logged).

Next up: the visual bugs above, then the Be a Pro close camera, right-stick camera orbit and camera-relative skating.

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
