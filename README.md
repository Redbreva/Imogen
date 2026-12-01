# Imogen (macOS Native Edition)

A standalone, native macOS recreation of Michael St. Aubyn's landmark 1986 BBC Micro / Micro Power puzzle-platformer **Imogen**, built in Swift with **AppKit**, **Metal**, **AVFoundation**, **GameController**, and **CoreHaptics** — zero external dependencies.

**Imogen** lets you guide the amnesiac wizard **Imogen** through all **16 puzzle chambers** — shifting dynamically between **Wizard**, **Cat**, **Monkey**, and **Duck** forms out of a shared pool of **150 transformations** to reclaim every Spell Fragment — with a dark-fantasy 2.5D normal-mapped HDR **Modern HD** visual overhaul alongside an **Arcade CRT** filter and a near pixel-perfect 1986 **BBC Micro Mode 4** monochrome mode.

## Gallery

| Title Screen | 1. Balloonacy (Modern HD) | 2. Dripping Stuff (Modern HD) |
|---|---|---|
| ![Title Screen](docs/00_title.png) | ![Balloonacy](docs/01_balloonacy_hd.png) | ![Dripping Stuff](docs/02_dripping_hd.png) |

| 4. Saxophobia (Cat Form) | 14. Duck Egg Blues (Monkey Form) | Arcade CRT Mode |
|---|---|---|
| ![Saxophobia](docs/03_saxophobia_hd.png) | ![Duck Egg Blues](docs/04_duck_egg_hd.png) | ![Arcade CRT](docs/06_crt.png) |

| BBC Micro Mode 4 | Compact 4:3 Resized Window | |
|---|---|---|
| ![BBC Micro Mode 4](docs/07_bbc_micro_mode4.png) | ![Resized Window](docs/10_resized_4x3.png) | |

## Key Features

- **PS5-2027 Dark-Fantasy Visuals & Dual-Atlas 2.5D Lighting**:
  - Painterly dark-fantasy hero sprites (**Wizard**, obsidian **Cat**, Capuchin **Monkey**, Mallard **Duck**, brindle **Whippet Guard Hound**, and **Baboon**) paired with carved gothic masonry, oak beams, wrought iron, and weathered bronze props.
  - Every Modern HD sprite carries a paired tangent-space normal map lit in real time by up to **12 dynamic lights** (flickering wall torches, Imogen's arcane lantern glow, Spell Fragment crystals, portal archways, and volumetric moonlight shafts streaming through gothic cathedral windows) inside an `rgba16Float` HDR Metal bloom + ACES filmic pipeline.
- **Authentic 1986 BBC Micro Mode 4 (`G` or View Menu)**:
  - Switches live to crisp 1-bit `#FFFFFF` monochrome line-art sprites on a `#000000` Mode 4 canvas with nearest-neighbor sampling, authentic top status header, and SN76489 3-channel square + LFSR noise SFX.
- **Reworked 48 kHz macOS Audio Engine**:
  - Real-time stereo chamber score featuring pipe organ, plucked harp/lute arpeggios, cathedral reverb, and form-specific / puzzle-specific acoustic SFX in HiRes modes.
- **All 16 Classic Chambers**:
  - *Balloonacy*, *Dripping Stuff*, *Whip-It*, *Saxophobia*, *Down and Out*, *Gnu Problem*, *Pavlov Was Here*, *Tender Hooks*, *Applesource*, *Hamster Jam*, *Follow-Me*, *Baboonacy*, *See-Sword*, *Duck Egg Blues*, *Fireworks*, and *Time Flies*.
  - Playable in **Classic Order**, **Authentic Shuffled Quest**, or direct **Chamber Select** (`View > Chamber Select`), with per-room reset (`R`) and optional Hint Scroll (`H`).
- **Aspect-Preserving Resizable Window**:
  - Resize freely down to `800×600` or toggle fullscreen (`F`) — the `640×512` (`5:4`) arena preserves exact 1:1 framing with zero clipping.

## Controls

- **Move / Climb**: `Arrow Keys` or `WASD` (classic `Z` / `X` also supported)
- **Jump / Fly (Duck)**: `Space` (or `Return` while moving)
- **Pick Up / Use Item**: `E` or `Return` (when standing)
- **Drop Carried Item**: `Q` or `C`
- **Shift Form**: `1` Wizard, `2` Cat, `3` Monkey, `4` Duck (`Tab` cycles)
- **Room Controls**: `R` Reset Room, `H` Toggle Hint, `G` Cycle Display Mode, `M` Mute, `F` Fullscreen, `Esc` / `P` Pause
- **Controllers**: Full DualSense / Xbox Wireless support with CoreHaptics rumble and form-reactive lightbar.

## Building & Testing

```zsh
swift test
./bundle_app.sh
open "Imogen.app"
```
