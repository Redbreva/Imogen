---
title: Imogen
subtitle: macOS Native Edition, version 2.0
cover: ../07_bbc_micro_mode4.png
cover_alt: BBC Micro Mode 4
palette: 3E2A73 6E56B8 ECE8F8
---
A native macOS recreation of Michael St. Aubyn’s 1986 BBC Micro puzzle platformer Imogen, from Micro Power, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You guide the amnesiac wizard Imogen through 16 puzzle chambers, changing between wizard, cat, monkey and duck to win back every spell fragment. Play in the original BBC Micro Mode 4 colours, or switch at any time to Modern HD or an Arcade CRT.

# Background

## The Story

When the townspeople of Egmain were besieged by a monstrous fire-breathing dragon, they called for the assistance of Imogen, a local wizard with powers of metamorphosis. Responding to their pleas, he transformed himself into a dragon even more powerful than the real one. The monster was quickly destroyed, but the strain of the transformation was so great that when Imogen returned to his normal state, his mind snapped. He forgot his friendship to the townspeople and used his power to destroy their crops, burn their houses, and fill the sky with black clouds so that the town was in permanent night. After a few weeks of this, a spokesman set forth to seek the advice of the greatest and wisest wizard in the land.

When the Great Wizard had heard the story he said: "The insanity will pass, but until that time he must be imprisoned. I shall design a cave to hold him and your craftsmen will construct it in the mountain that overlooks the town." "How will we know when to release him?" asked the spokesman. "He will free himself when the time is right. I shall provide the spell for his release and split it in twain four times. The sixteen pieces will then be placed within the cavern and the route to each guarded by a test of stamina and intelligence. Only when he is fully recovered will he be able to retrieve the entire spell and set himself free." So Imogen was secured, ready to begin his quest for freedom.

## Aim of the Game

The objective is to assemble all sixteen spell fragments by solving the themed puzzles in each of the sixteen sections of the mountain cavern. Once every piece has been recovered, the completed spell can be activated to escape from the cavern.

It is not possible to be killed off, although the number of times you can change character is limited (**150 transformations** across the quest). As a **Wizard**, you can pick up, carry, and use objects discovered in the caves, and transform into different creatures — a **Monkey** to climb ropes and trees, a **Cat** to leap rocks and wide chasms, and in later chambers a winged **Duck** to take flight. You can enter a new section either by finding and activating the spell fragment in your current chamber, or by using a chamber password or Chamber Select.

\pagebreak

# Gallery

| ![Title Screen](../00_title.png) | ![1. Balloonacy (Modern HD)](../01_balloonacy_hd.png) | ![Arcane Morph Wheel (DualSense)](../11_morph_wheel.png) |
|---|---|---|
| ![Wizard Stride (Modern HD)](../21_wizard_walk_hd.png) | ![Cat Mid-Leap (Modern HD)](../19_cat_leap_hd.png) | ![Monkey Rope Climb (Modern HD)](../18_monkey_climb_hd.png) |
| ![Duck Wingbeat (Modern HD)](../22_duck_flight_hd.png) | ![1986 BBC BASIC Manual](../12_instructions_hd.png) | ![BBC Micro Mode 4](../07_bbc_micro_mode4.png) |

# What's New in v2.0
- **Full Multi-Frame Hero & Creature Animations**:
  - **Wizard (10 frames)**: 6-frame distance-locked bipedal walk cycle, dedicated jump and cyan-flare casting poses, and a 3/4-front pivot turn when reversing direction.
  - **Cat (13 frames)**: 8-frame full-stride walk/run cycle locked to paw travel, mid-leap/fall poses, and idle sit/curled-rest states.
  - **Monkey (10 frames)**: Multi-frame walk, leap, and 4-frame hand-over-hand rope climbing with automatic top-of-ledge mantling.
  - **Mallard Duck (6 frames)**: Full continuous wingbeat cycle with dynamic flap cadence and unclipped webbed-foot/wingtip framing.
- **Crystal-Clear HiRes Lighting & PS5-Grade Prop Overhaul**:
  - Removed hazy fullscreen glare in favor of crisp normal-mapped masonry, painterly dark-fantasy inventory relics/furniture/trees, and a high-contrast macOS Dock AppIcon.
- **Pixel-Authentic 1986 BBC Micro Mode 4 (G or View Menu)**:
  - Authentic cyan/yellow BBC Mode 4 sprite-to-playfield scaling, top status HUD with interactive **Save (F5)**, **Music (M)**, **Password Warp (? / /)**, and **Status Info (!)** icons, plus nearest-neighbor rendering and SN76489 3-channel + LFSR noise audio.
- **PS5 DualSense & Xbox One Bluetooth Controller Support**:
  - Native GameController + CoreHaptics support featuring a zero-waste **Arcane Morph Wheel** (L1/R1 / LB/RB + Left Stick) and instant **Quick Morph** chords (L2/LT + Face Buttons), plus reactive DualSense lightbar feedback.
- **In-Game 1986 BBC BASIC Manual & Level Hints (I / P / H)**:
  - Browse the original 1986 instructions book (in Modern HD parchment or authentic BBC Mode 7 Teletext) from the Title screen, Pause menu, or Help menu, warp via all 16 classic room passwords (P), and toggle word-wrapped chamber hints (H) in both HiRes and BBC Micro modes.

# Key Features
- **All 16 Classic Chambers**:
  - *Balloonacy*, *Dripping Stuff*, *Whip-It*, *Saxophobia*, *Down and Out*, *Gnu Problem*, *Pavlov Was Here*, *Tender Hooks*, *Applesource*, *Hamster Jam*, *Follow-Me*, *Baboonacy*, *See-Sword*, *Duck Egg Blues*, *Fireworks*, and *Time Flies*.
  - Playable in **Classic Order**, **Authentic Shuffled Quest**, or direct **Chamber Select** (View > Chamber Select), with per-room reset (R) and word-wrapped Hint Scroll (H).
- **48 kHz Stereo Chamber Score**:
  - Real-time AVAudioEngine pipe-organ and harp/lute music with cathedral reverb and form/item-specific SFX in HiRes/CRT, switching live to authentic BBC SN76489 synthesis in BBC Micro mode.
- **Aspect-Preserving Resizable Window**:
  - Resize freely down to 800×600 or toggle fullscreen (F) — the 640×512 (5:4) arena preserves exact 1:1 framing with zero clipping.

# Controls
- **Move / Climb**: Arrow Keys or WASD (classic Z / X also supported)
- **Jump / Fly (Duck)**: Space (or Return while moving)
- **Pick Up / Use Item**: E or Return (when standing)
- **Drop Carried Item**: Q or C
- **Shift Form**: 1 Wizard, 2 Cat, 3 Monkey, 4 Duck (Tab cycles)
- **Tools & Shortcuts**: H Toggle Hint, I Instructions Manual, P / / Password Warp, R Reset Room, G Cycle Display Mode, F5 Save Checkpoint, F9 Load Checkpoint, M Mute, F Fullscreen, Esc Pause
- **Controllers (PS5 DualSense / Xbox Wireless)**: Hold L1/R1 (LB/RB) + Left Stick for Morph Wheel, or L2 (LT) + Face Buttons for Quick Morph; hold Create/View to Reset Room

# Building & Testing

Everything builds outside iCloud Drive, in `~/Developer/Builds/Imogen` (`IMOGEN_BUILD_DIR` to change it).

```
./run_tests.sh
./bundle_app.sh
open ~/Developer/Builds/Imogen/Imogen.app
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Imogen/dist/`):

```
./package_release.sh 2.0
```
