# Imogen (macOS Native Edition) — v2.0

A standalone, native macOS recreation of Michael St. Aubyn's landmark 1986 BBC Micro / Micro Power puzzle-platformer **Imogen**, built in Swift with **AppKit**, **Metal**, **AVFoundation**, **GameController**, and **CoreHaptics** — zero external dependencies.

**Imogen** lets you guide the amnesiac wizard **Imogen** through all **16 puzzle chambers** — shifting dynamically between **Wizard**, **Cat**, **Monkey**, and **Duck** forms out of a shared pool of **150 transformations** to reclaim every Spell Fragment — with a dark-fantasy 2.5D normal-mapped HDR **Modern HD** visual overhaul alongside an **Arcade CRT** filter and a pixel-authentic 1986 **BBC Micro Mode 4** cyan/yellow mode.

## Gallery

| Title Screen | 1. Balloonacy (Modern HD) | Arcane Morph Wheel (DualSense) |
|---|---|---|
| ![Title Screen](docs/00_title.png) | ![Balloonacy](docs/01_balloonacy_hd.png) | ![Morph Wheel](docs/11_morph_wheel.png) |

| Wizard Stride (Modern HD) | Cat Mid-Leap (Modern HD) | Monkey Rope Climb (Modern HD) |
|---|---|---|
| ![Wizard Walk](docs/21_wizard_walk_hd.png) | ![Cat Leap](docs/19_cat_leap_hd.png) | ![Monkey Climb](docs/18_monkey_climb_hd.png) |

| Duck Wingbeat (Modern HD) | 1986 BBC BASIC Manual | BBC Micro Mode 4 |
|---|---|---|
| ![Duck Flight](docs/22_duck_flight_hd.png) | ![Instructions Manual](docs/12_instructions_hd.png) | ![BBC Micro Mode 4](docs/07_bbc_micro_mode4.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v2.0** | Current version (this code) | `Imogen-v2.0-macOS-arm64.dmg`, `Imogen-v2.0-macOS-arm64.zip` |
| **v1.0** | First release | `Imogen-v1.0-macOS-arm64.dmg`, `Imogen-v1.0-macOS-arm64.zip` |

Both are on the [Releases](../../releases) page. The app is ad hoc signed, not notarised: the first time, right-click **Imogen.app** and choose **Open** (or allow it in **System Settings › Privacy & Security**).

## What's New in v2.0

- **Full Multi-Frame Hero & Creature Animations**:
  - **Wizard (10 frames)**: 6-frame distance-locked bipedal walk cycle, dedicated jump and cyan-flare casting poses, and a 3/4-front pivot turn when reversing direction.
  - **Cat (13 frames)**: 8-frame full-stride walk/run cycle locked to paw travel, mid-leap/fall poses, and idle sit/curled-rest states.
  - **Monkey (10 frames)**: Multi-frame walk, leap, and 4-frame hand-over-hand rope climbing with automatic top-of-ledge mantling.
  - **Mallard Duck (6 frames)**: Full continuous wingbeat cycle with dynamic flap cadence and unclipped webbed-foot/wingtip framing.
- **Crystal-Clear HiRes Lighting & PS5-Grade Prop Overhaul**:
  - Removed hazy fullscreen glare in favor of crisp normal-mapped masonry, painterly dark-fantasy inventory relics/furniture/trees, and a high-contrast macOS Dock AppIcon.
- **Pixel-Authentic 1986 BBC Micro Mode 4 (`G` or View Menu)**:
  - Authentic cyan/yellow BBC Mode 4 sprite-to-playfield scaling, top status HUD with interactive **Save (`F5`)**, **Music (`M`)**, **Password Warp (`?` / `/`)**, and **Status Info (`!`)** icons, plus nearest-neighbor rendering and SN76489 3-channel + LFSR noise audio.
- **PS5 DualSense & Xbox One Bluetooth Controller Support**:
  - Native `GameController` + `CoreHaptics` support featuring a zero-waste **Arcane Morph Wheel** (`L1`/`R1` / `LB`/`RB` + Left Stick) and instant **Quick Morph** chords (`L2`/`LT` + Face Buttons), plus reactive DualSense lightbar feedback.
- **In-Game 1986 BBC BASIC Manual & Level Hints (`I` / `P` / `H`)**:
  - Browse the original 1986 instructions book (in Modern HD parchment or authentic BBC Mode 7 Teletext) from the Title screen, Pause menu, or Help menu, warp via all 16 classic room passwords (`P`), and toggle word-wrapped chamber hints (`H`) in both HiRes and BBC Micro modes.

## Key Features

- **All 16 Classic Chambers**:
  - *Balloonacy*, *Dripping Stuff*, *Whip-It*, *Saxophobia*, *Down and Out*, *Gnu Problem*, *Pavlov Was Here*, *Tender Hooks*, *Applesource*, *Hamster Jam*, *Follow-Me*, *Baboonacy*, *See-Sword*, *Duck Egg Blues*, *Fireworks*, and *Time Flies*.
  - Playable in **Classic Order**, **Authentic Shuffled Quest**, or direct **Chamber Select** (`View > Chamber Select`), with per-room reset (`R`) and word-wrapped Hint Scroll (`H`).
- **48 kHz Stereo Chamber Score**:
  - Real-time `AVAudioEngine` pipe-organ and harp/lute music with cathedral reverb and form/item-specific SFX in HiRes/CRT, switching live to authentic BBC SN76489 synthesis in BBC Micro mode.
- **Aspect-Preserving Resizable Window**:
  - Resize freely down to `800×600` or toggle fullscreen (`F`) — the `640×512` (`5:4`) arena preserves exact 1:1 framing with zero clipping.

## Controls

- **Move / Climb**: `Arrow Keys` or `WASD` (classic `Z` / `X` also supported)
- **Jump / Fly (Duck)**: `Space` (or `Return` while moving)
- **Pick Up / Use Item**: `E` or `Return` (when standing)
- **Drop Carried Item**: `Q` or `C`
- **Shift Form**: `1` Wizard, `2` Cat, `3` Monkey, `4` Duck (`Tab` cycles)
- **Tools & Shortcuts**: `H` Toggle Hint, `I` Instructions Manual, `P` / `/` Password Warp, `R` Reset Room, `G` Cycle Display Mode, `F5` Save Checkpoint, `F9` Load Checkpoint, `M` Mute, `F` Fullscreen, `Esc` Pause
- **Controllers (PS5 DualSense / Xbox Wireless)**: Hold `L1`/`R1` (`LB`/`RB`) + Left Stick for Morph Wheel, or `L2` (`LT`) + Face Buttons for Quick Morph; hold `Create`/`View` to Reset Room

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
./package_release.sh 2.0
```

## Project Structure

| Path | What |
|---|---|
| `Sources/ImogenCore/` | The game: engine (`ImogenEngine.swift`), the 16 chambers (`LevelData.swift`), saved progress |
| `Sources/ImogenApp/` | The Mac app: Metal renderer and shaders (`Renderer.swift`, `Shaders.swift`), art and sprite atlas, screens and effects, audio, input, app icon and `--snapshot`, the original sprite bank (`SpriteBankData.swift`) and the in-game manual (`InstructionsBook.swift`) |
| `Tests/ImogenCoreTests/` | The tests |
| `reference/` | The 1986 instructions in BBC BASIC, and the art sources and scripts behind the sprites |
| `assets/` | The app icon |
| `docs/` | The gallery pictures, and `guide/` (the user guide's source) |
| `bundle_app.sh`, `run_tests.sh`, `package_release.sh` | Build the app, run the tests, make the release downloads |
