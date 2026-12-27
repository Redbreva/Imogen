# Imogen (macOS Native Edition) — v2.4

A standalone, native macOS recreation of Michael St. Aubyn's landmark 1986 BBC Micro / Micro Power puzzle-platformer **Imogen**, built in Swift with **AppKit**, **Metal**, **AVFoundation**, **GameController**, and **CoreHaptics** — zero external dependencies.

**Imogen** lets you guide the amnesiac wizard **Imogen** through all **16 puzzle chambers** — shifting dynamically between **Wizard**, **Cat**, **Monkey**, and **Duck** forms out of a shared pool of **150 transformations** to reclaim every Spell Fragment — in a fixed `4:3` BBC-style frame with the twelve red function keys (`F1`–`F12`), switching live between a dark-fantasy 2.5D normal-mapped HDR **Hi-Res** mode and a pixel-authentic 1986 **BBC Micro Mode 4** cyan/yellow mode.

## Gallery

| Title Screen (Hi-Res) | Title Screen (BBC Micro) | 1. Balloonacy (Hi-Res) |
|---|---|---|
| ![Title Screen](docs/00_title.png) | ![Title Screen BBC Micro](docs/01_title_micro.png) | ![Balloonacy](docs/02_balloonacy_hd.png) |

| Arcane Morph Wheel (DualSense) | Wizard Stride (Hi-Res) | Cat Mid-Leap (Hi-Res) |
|---|---|---|
| ![Morph Wheel](docs/11_morph_wheel.png) | ![Wizard Walk](docs/21_wizard_walk_hd.png) | ![Cat Leap](docs/19_cat_leap_hd.png) |

| Monkey Rope Climb (Hi-Res) | Duck Wingbeat (Hi-Res) | BBC Micro Mode 4 |
|---|---|---|
| ![Monkey Climb](docs/18_monkey_climb_hd.png) | ![Duck Flight](docs/22_duck_flight_hd.png) | ![BBC Micro Mode 4](docs/07_bbc_micro_mode4.png) |

| 1986 BBC BASIC Manual | Controls (`F6`) | Chambers & Passwords (`F7`) |
|---|---|---|
| ![Instructions Manual](docs/12_instructions_hd.png) | ![Controls](docs/10_controls.png) | ![Chambers & Passwords](docs/15_chambers.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v2.4** | New title page (this code) | `Imogen-v2.4-macOS-arm64.dmg`, `Imogen-v2.4-macOS-arm64.zip` |
| **v2.3** | Remembered display | `Imogen-v2.3-macOS-arm64.dmg`, `Imogen-v2.3-macOS-arm64.zip` |
| **v2.2** | Controller pause and low-battery warning | `Imogen-v2.2-macOS-arm64.dmg`, `Imogen-v2.2-macOS-arm64.zip` |
| **v2.1** | The BBC frame and function-key strip | `Imogen-v2.1-macOS-arm64.dmg`, `Imogen-v2.1-macOS-arm64.zip` |
| **v2.0** | Earlier release | `Imogen-v2.0-macOS-arm64.dmg`, `Imogen-v2.0-macOS-arm64.zip` |
| **v1.0** | First release | `Imogen-v1.0-macOS-arm64.dmg`, `Imogen-v1.0-macOS-arm64.zip` |

All are on the [Releases](../../releases) page. The app is ad hoc signed, not notarised: the first time, right-click **Imogen.app** and choose **Open** (or allow it in **System Settings › Privacy & Security**).

## What's New in v2.4

- **A new title page**, like the other games in the series: new lettering, how to start, and your progress through the chambers, over a chamber from the game.
- **A clean start**: the key or button that starts a game is no longer also taken as your first move or shot in it.

## What Was New in v2.3

- **The game remembers your display**: it now starts in the BBC Micro picture the first time (it always started in Hi-Res), then in whichever you last chose with `F12`.

The game is unchanged.

## What Was New in v2.2

- **Losing the controller pauses the game**, and the pause screen says when it has reconnected. `Space` or `F1` carries on with the keyboard.
- **Low-battery warning** for the controller.
- **A clearer pause screen**, showing which controls are chosen and that `F11` ends the game.
- **App icon** in the same shape as the rest of the series.

## What Was New in v2.1

- **The BBC frame**: a fixed `4:3` picture (`1024 × 768`) over a strip of twelve red BBC function keys (`1024 × 832` window, aspect-locked and letterboxed in black down to `640 × 520`). Side panels, background grid, border rail, and in-game title/pause menus have gone.
- **Top & bottom HUD bands**: in Hi-Res, `CHAMBER`, `SPELLS`, and `CHANGES` sit along the top black band, with the four form pills (`1`–`4`) and `CARRYING` status along the bottom. BBC Micro Mode 4 keeps the authentic 1986 yellow icon bar along the top and chamber title/hints along the bottom.
- **Function keys (`F1`–`F12`)**: **F1** Play / Resume, **F2** Pause, **F3** Sound, **F4** Music, **F5** Manual, **F6** Controls, **F7** Chambers & Passwords, **F8** Control (`KEYS` / `JOYSTICK`), **F9** Quest Order (on title) / Hint (in game), **F10** Full screen, **F11** Title, **F12** Hi-Res ON/OFF.
- **F8 chooses `KEYS` or `JOYSTICK`**: keyboard-only by default and remembered across launches; controller input and the Morph Wheel are active when `JOYSTICK` is selected.
- **Two pictures, not three**: Arcade CRT mode has been removed; `F12` (`G`) toggles between Hi-Res and BBC Micro Mode 4.
- **Period BBC Micro title**: in BBC Micro mode, the title page displays `IMOGEN` in 8 × 8 character-cell MODE 2 block letters.
- **Unified Chambers & Passwords page (`F7`)**: combines the 16-chamber completion progress, current room hint, checkpoint status, and classic `A`–`P` password warp in one full-frame page, alongside the **1986 Manual (`F5`)**, **Controls (`F6`)**, and a plain **PAUSED** overlay.
- **Refreshed 1024 px gallery & user guide** matching the rest of the BBC collection.

## Key Features

- **All 16 Classic Chambers**:
  - *Balloonacy*, *Dripping Stuff*, *Whip-It*, *Saxophobia*, *Down and Out*, *Gnu Problem*, *Pavlov Was Here*, *Tender Hooks*, *Applesource*, *Hamster Jam*, *Follow-Me*, *Baboonacy*, *See-Sword*, *Duck Egg Blues*, *Fireworks*, and *Time Flies*.
  - Playable in **Classic Order** or **Authentic Shuffled Quest** (`F9` on Title), or direct **Chamber Select** (`View > Chamber Select`), with per-room reset (`R`) and word-wrapped Hint Scroll (`F9` / `H`).
- **48 kHz Stereo Chamber Score**:
  - Real-time `AVAudioEngine` pipe-organ and harp/lute music with cathedral reverb and form/item-specific SFX in Hi-Res, switching live to authentic BBC SN76489 synthesis in BBC Micro mode.
- **Aspect-Preserving BBC Frame Window**:
  - Fixed `1024 × 832` frame (`4:3` picture over the 64-pt function-key strip), aspect-locked and letterboxed in black down to `640 × 520` or in fullscreen (`F10` / `F`).

## Controls

- **Move / Climb**: `Arrow Keys` or `WASD` (classic `Z` / `X` also supported)
- **Jump / Fly (Duck)**: `Space` (or `Return` while moving)
- **Pick Up / Use Item**: `E` or `Return` (when standing)
- **Drop Carried Item**: `Q` or `C`
- **Shift Form**: `1` Wizard, `2` Cat, `3` Monkey, `4` Duck (`Tab` cycles)
- **Function Keys (`F1`–`F12`)**: `F1` Play/Resume, `F2` Pause, `F3`/`M` Mute, `F4` Music, `F5` Manual, `F6` Controls, `F7`/`/` Chambers & Passwords, `F8` Keys/Joystick, `F9`/`H` Quest Order / Hint, `F10`/`F` Fullscreen, `F11` Title, `F12`/`G` Hi-Res/BBC Micro
- **Shortcuts**: `R` Reset Room, `Cmd+S` Save Checkpoint, `Cmd+L` Load Checkpoint, `Esc` Pause / Close Page
- **Controllers (PS5 DualSense / Xbox Wireless, via `F8`)**: Hold `L1`/`R1` (`LB`/`RB`) + Left Stick for Morph Wheel, or `L2` (`LT`) + Face Buttons for Quick Morph; hold `Create`/`View` to Reset Room

## User Guide

The illustrated user guide, `Imogen_UserGuide.pdf`, is packed beside the app in the release downloads (from the next release on).

It is built from `docs/guide/Imogen_UserGuide.md` by `python3 docs/guide/build_guide.py` (it needs `wordcraft-cli`, and Swift to check the page layout). Edit the Markdown, not the PDF: the PDF is not kept in the repository, and `./package_release.sh` rebuilds it.

## Building & Testing

Everything builds outside iCloud Drive, in `~/Developer/Builds/Imogen` (`IMOGEN_BUILD_DIR` to change it).

```zsh
./run_tests.sh
./bundle_app.sh
open ~/Developer/Builds/Imogen/Imogen.app
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Imogen/dist/`):

```zsh
./package_release.sh 2.4
```

### In a browser

`Web` builds the same game for a web browser, from the same source: see [Web/README.md](Web/README.md). It is not part of the
Mac downloads, and the Mac app doesn't need it.

## Project Structure

| Path | What |
|---|---|
| `Sources/ImogenCore/` | The game: engine (`ImogenEngine.swift`), the 16 chambers (`LevelData.swift`), saved progress |
| `Sources/ImogenApp/` | The Mac app: BBC Frame & title (`BBCFrame.swift`, `BBCTitle.swift`), Metal renderer and shaders (`Renderer.swift`, `Shaders.swift`), art and sprite atlas, screens and effects, audio, input, app icon and `--snapshot`, the original sprite bank (`SpriteBankData.swift`) and the in-game manual (`InstructionsBook.swift`) |
| `Tests/ImogenCoreTests/` | The tests |
| `reference/` | The 1986 instructions in BBC BASIC, and the art sources and scripts behind the sprites |
| `assets/` | The app icon |
| `docs/` | The gallery pictures, and `guide/` (the user guide's source) |
| `Web/` | The browser version: its own shaders and settings; the rest is shared, in BBCGameKit |
| `bundle_app.sh`, `run_tests.sh`, `package_release.sh` | Build the app, run the tests, make the release downloads |
