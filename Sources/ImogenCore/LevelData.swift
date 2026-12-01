import Foundation

/// Handcrafted definitions for all 16 classic BBC Micro Imogen rooms
/// mapped cleanly to the 640x512 (2x Mode 4 320x256) logical playfield.
public enum LevelData {
    private static func walls(prefix: String, style: PlatformStyle = .stone) -> [PlatformTile] {
        [
            PlatformTile(id: "\(prefix)_floor",   rect: Rect(x: 0,   y: 480, width: 640, height: 32), style: style),
            PlatformTile(id: "\(prefix)_ceiling", rect: Rect(x: 0,   y: 0,   width: 640, height: 24), style: style),
            PlatformTile(id: "\(prefix)_wallL",   rect: Rect(x: 0,   y: 24,  width: 16,  height: 456), style: style),
            PlatformTile(id: "\(prefix)_wallR",   rect: Rect(x: 624, y: 24,  width: 16,  height: 456), style: style)
        ]
    }

    public static let allLevels: [LevelDef] = [
        // 1. BALLOONACY
        LevelDef(
            number: 1,
            codeName: "balloonacy",
            title: "BALLOONACY",
            theme: .cathedralVault,
            hint: "Climb the west rope as Monkey, collect the Bow as Wizard, pop the Balloon Chair and clear the Nursery Guardian!",
            spawnPos: Vec2(72, 480),
            spellPos: Vec2(560, 148),
            teleportPos: Vec2(575, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L1", style: .stone) + [
                PlatformTile(id: "L1_leftLow",   rect: Rect(x: 16,  y: 356, width: 176, height: 22), style: .timber),
                PlatformTile(id: "L1_leftHigh",  rect: Rect(x: 16,  y: 204, width: 170, height: 22), style: .stone),
                PlatformTile(id: "L1_midBridge", rect: Rect(x: 246, y: 288, width: 148, height: 22), style: .timber),
                PlatformTile(id: "L1_topEast",   rect: Rect(x: 420, y: 176, width: 204, height: 24), style: .stone),
                PlatformTile(id: "L1_chairStep", rect: Rect(x: 360, y: 392, width: 96,  height: 20), style: .timber),
                PlatformTile(id: "L1_gate",      rect: Rect(x: 492, y: 396, width: 22,  height: 84), style: .doorIron)
            ],
            ropes: [
                RopeDef(id: "L1_ropeL", x: 158, topY: 204, bottomY: 472),
                RopeDef(id: "L1_ropeM", x: 320, topY: 176, bottomY: 288)
            ],
            items: [
                ItemInstance(id: "L1_bow", kind: .bowAndArrow, pos: Vec2(76, 204))
            ],
            props: [
                PropInstance(id: "L1_balloon", kind: .balloonChair, pos: Vec2(464, 176), size: Vec2(42, 54)),
                PropInstance(id: "L1_baby",    kind: .babyObstacle, pos: Vec2(510, 176), size: Vec2(36, 40), linkedId: "L1_gate")
            ],
            torches: [
                LightAnchor(pos: Vec2(96, 150), radius: 195),
                LightAnchor(pos: Vec2(320, 230), radius: 205),
                LightAnchor(pos: Vec2(540, 128), radius: 190)
            ],
            skylightX: [215, 435]
        ),

        // 2. DRIPPING STUFF
        LevelDef(
            number: 2,
            codeName: "dripping_stuff",
            title: "DRIPPING STUFF",
            theme: .floodedCistern,
            hint: "Fill the Flask from the overflowing Bucket, water the Sprouting Vine twice, gather Poison upstairs, and taint the Hound's Bowl.",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(560, 464),
            teleportPos: Vec2(584, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L2", style: .brick) + [
                PlatformTile(id: "L2_midW",    rect: Rect(x: 16,  y: 344, width: 240, height: 22), style: .stone),
                PlatformTile(id: "L2_potPlat", rect: Rect(x: 244, y: 248, width: 120, height: 22), style: .timber),
                PlatformTile(id: "L2_upperE",  rect: Rect(x: 340, y: 140, width: 284, height: 24), style: .brick),
                PlatformTile(id: "L2_vault",   rect: Rect(x: 492, y: 388, width: 132, height: 22), style: .stone),
                PlatformTile(id: "L2_door",    rect: Rect(x: 492, y: 410, width: 22,  height: 70), style: .doorIron)
            ],
            ropes: [
                RopeDef(id: "L2_ropeLow", x: 100, topY: 344, bottomY: 472),
                RopeDef(id: "L2_vineRope", x: 304, topY: 140, bottomY: 344, visible: false)
            ],
            items: [
                ItemInstance(id: "L2_bottle", kind: .bottleEmpty, pos: Vec2(138, 480))
            ],
            props: [
                PropInstance(id: "L2_bucket", kind: .waterBucket, pos: Vec2(218, 480), size: Vec2(36, 40)),
                PropInstance(id: "L2_vine",   kind: .vinePlant,   pos: Vec2(304, 248), size: Vec2(38, 44), linkedId: "L2_vineRope"),
                PropInstance(id: "L2_drip",   kind: .poisonDrip,  pos: Vec2(520, 140), size: Vec2(40, 48)),
                PropInstance(id: "L2_bowl",   kind: .dogBowl,     pos: Vec2(396, 480), size: Vec2(34, 20), linkedId: "L2_dog"),
                PropInstance(id: "L2_dog",    kind: .dogWhippet,  pos: Vec2(452, 480), size: Vec2(46, 38), linkedId: "L2_door")
            ],
            torches: [
                LightAnchor(pos: Vec2(78, 300), radius: 190),
                LightAnchor(pos: Vec2(315, 195), radius: 205),
                LightAnchor(pos: Vec2(530, 96), radius: 185, r: 0.45, g: 0.95, b: 0.55)
            ],
            skylightX: [180, 440]
        ),

        // 3. WHIP-IT
        LevelDef(
            number: 3,
            codeName: "whip_it",
            title: "WHIP-IT",
            theme: .cathedralVault,
            hint: "Crack the Leather Whip to drive the Whippet back, leap the chasm as Cat for the Toad, and speak beneath the Sign!",
            spawnPos: Vec2(66, 480),
            spellPos: Vec2(560, 294),
            teleportPos: Vec2(582, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L3", style: .stone) + [
                PlatformTile(id: "L3_westLoft",  rect: Rect(x: 16,  y: 248, width: 170, height: 22), style: .timber),
                PlatformTile(id: "L3_dogLedge",  rect: Rect(x: 204, y: 332, width: 208, height: 24), style: .stone),
                PlatformTile(id: "L3_eastLedge", rect: Rect(x: 496, y: 320, width: 128, height: 24), style: .stone),
                PlatformTile(id: "L3_catIsland", rect: Rect(x: 460, y: 176, width: 164, height: 22), style: .timber),
                PlatformTile(id: "L3_speakPlat", rect: Rect(x: 210, y: 176, width: 140, height: 22), style: .timber),
                PlatformTile(id: "L3_door",      rect: Rect(x: 504, y: 344, width: 22,  height: 136), style: .doorIron)
            ],
            ropes: [
                RopeDef(id: "L3_ropeW", x: 144, topY: 176, bottomY: 472),
                RopeDef(id: "L3_ropeE", x: 432, topY: 176, bottomY: 332)
            ],
            items: [
                ItemInstance(id: "L3_whip", kind: .whip, pos: Vec2(72, 248)),
                ItemInstance(id: "L3_frog", kind: .frog, pos: Vec2(552, 176))
            ],
            props: [
                PropInstance(id: "L3_dog",  kind: .dogWhippet, pos: Vec2(280, 332), size: Vec2(46, 38)),
                PropInstance(id: "L3_sign", kind: .signSpeak,  pos: Vec2(276, 176), size: Vec2(46, 52), linkedId: "L3_door")
            ],
            torches: [
                LightAnchor(pos: Vec2(94, 200), radius: 190),
                LightAnchor(pos: Vec2(290, 286), radius: 205),
                LightAnchor(pos: Vec2(548, 128), radius: 190)
            ],
            skylightX: [240, 480]
        ),

        // 4. SAXOPHOBIA
        LevelDef(
            number: 4,
            codeName: "saxophobia",
            title: "SAXOPHOBIA",
            theme: .bellTower,
            hint: "Carry the Brass Horn onto the central Trapdoor to drop it open, then play it beside the sleeping Guardian!",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(560, 464),
            teleportPos: Vec2(582, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L4", style: .brick) + [
                PlatformTile(id: "L4_westPlat",  rect: Rect(x: 16,  y: 344, width: 196, height: 22), style: .timber),
                PlatformTile(id: "L4_saxLoft",   rect: Rect(x: 16,  y: 196, width: 164, height: 22), style: .timber),
                PlatformTile(id: "L4_midL",      rect: Rect(x: 244, y: 268, width: 64,  height: 22), style: .stone),
                PlatformTile(id: "L4_trapdoor",  rect: Rect(x: 308, y: 268, width: 72,  height: 18), style: .trapdoor),
                PlatformTile(id: "L4_midR",      rect: Rect(x: 380, y: 268, width: 120, height: 22), style: .stone),
                PlatformTile(id: "L4_door",      rect: Rect(x: 472, y: 396, width: 22,  height: 84), style: .doorWood)
            ],
            ropes: [
                RopeDef(id: "L4_ropeW", x: 140, topY: 196, bottomY: 472)
            ],
            items: [
                ItemInstance(id: "L4_sax", kind: .saxophone, pos: Vec2(68, 196))
            ],
            props: [
                PropInstance(id: "L4_baby", kind: .babyObstacle, pos: Vec2(438, 480), size: Vec2(36, 40), linkedId: "L4_door")
            ],
            torches: [
                LightAnchor(pos: Vec2(100, 148), radius: 195),
                LightAnchor(pos: Vec2(344, 218), radius: 215),
                LightAnchor(pos: Vec2(534, 420), radius: 185)
            ],
            skylightX: [190, 440]
        ),

        // 5. DOWN AND OUT
        LevelDef(
            number: 5,
            codeName: "down_and_out",
            title: "DOWN AND OUT",
            theme: .alchemistCellar,
            hint: "Overturn the Powder Keg, scoop Gunpowder into the Iron Bowl, place it above the Trapdoor, and touch it with a Lit Taper.",
            spawnPos: Vec2(72, 480),
            spellPos: Vec2(344, 464),
            teleportPos: Vec2(380, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L5", style: .brick) + [
                PlatformTile(id: "L5_bunkerL",  rect: Rect(x: 248, y: 384, width: 22,  height: 96), style: .brick),
                PlatformTile(id: "L5_bunkerR",  rect: Rect(x: 438, y: 384, width: 22,  height: 96), style: .brick),
                PlatformTile(id: "L5_trapdoor", rect: Rect(x: 270, y: 384, width: 168, height: 22), style: .trapdoor),
                PlatformTile(id: "L5_ledgeW",   rect: Rect(x: 16,  y: 292, width: 210, height: 22), style: .timber),
                PlatformTile(id: "L5_ledgeE",   rect: Rect(x: 454, y: 276, width: 170, height: 22), style: .stone),
                PlatformTile(id: "L5_highM",    rect: Rect(x: 244, y: 176, width: 170, height: 22), style: .timber)
            ],
            ropes: [
                RopeDef(id: "L5_ropeW", x: 180, topY: 176, bottomY: 472),
                RopeDef(id: "L5_ropeE", x: 500, topY: 176, bottomY: 276)
            ],
            items: [
                ItemInstance(id: "L5_bowl",  kind: .bowlEmpty,  pos: Vec2(74, 292)),
                ItemInstance(id: "L5_taper", kind: .taperUnlit, pos: Vec2(560, 276))
            ],
            props: [
                PropInstance(id: "L5_tnt",     kind: .tntBarrel,  pos: Vec2(334, 176), size: Vec2(38, 44), linkedId: "L5_powder"),
                PropInstance(id: "L5_powder",  kind: .powderPile, pos: Vec2(376, 176), size: Vec2(38, 22), state: 0),
                PropInstance(id: "L5_brazier", kind: .brazier,    pos: Vec2(506, 480), size: Vec2(34, 42)),
                PropInstance(id: "L5_target",  kind: .fuseSocket, pos: Vec2(354, 384), size: Vec2(44, 28), linkedId: "L5_trapdoor")
            ],
            torches: [
                LightAnchor(pos: Vec2(100, 240), radius: 195),
                LightAnchor(pos: Vec2(330, 128), radius: 195),
                LightAnchor(pos: Vec2(506, 444), radius: 220, r: 1.0, g: 0.56, b: 0.20)
            ],
            skylightX: [160, 480]
        ),

        // 6. GNU PROBLEM
        LevelDef(
            number: 6,
            codeName: "gnu_problem",
            title: "GNU PROBLEM",
            theme: .clockworkSpire,
            hint: "Take the Flint Pistol, shoot the 'NO CLIMBING' sign clear of the rope, climb for the Iron Axe, and hew down the Oak Door.",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(562, 232),
            teleportPos: Vec2(582, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L6", style: .stone) + [
                PlatformTile(id: "L6_midW",   rect: Rect(x: 16,  y: 336, width: 178, height: 22), style: .timber),
                PlatformTile(id: "L6_topW",   rect: Rect(x: 16,  y: 168, width: 224, height: 22), style: .stone),
                PlatformTile(id: "L6_topE",   rect: Rect(x: 344, y: 168, width: 280, height: 22), style: .stone),
                PlatformTile(id: "L6_vault",  rect: Rect(x: 454, y: 260, width: 170, height: 22), style: .timber),
                PlatformTile(id: "L6_door",   rect: Rect(x: 470, y: 392, width: 24,  height: 88), style: .doorWood)
            ],
            ropes: [
                RopeDef(id: "L6_ropeW", x: 146, topY: 168, bottomY: 472),
                RopeDef(id: "L6_ropeE", x: 386, topY: 168, bottomY: 472)
            ],
            items: [
                ItemInstance(id: "L6_gun", kind: .revolver, pos: Vec2(106, 336)),
                ItemInstance(id: "L6_axe", kind: .axe,      pos: Vec2(552, 168))
            ],
            props: [
                PropInstance(id: "L6_baby", kind: .babyObstacle, pos: Vec2(288, 480), size: Vec2(36, 40)),
                PropInstance(id: "L6_sign", kind: .signGnu,      pos: Vec2(386, 300), size: Vec2(58, 36), linkedId: "L6_ropeE")
            ],
            torches: [
                LightAnchor(pos: Vec2(94, 120), radius: 195),
                LightAnchor(pos: Vec2(386, 120), radius: 195),
                LightAnchor(pos: Vec2(544, 424), radius: 195)
            ],
            skylightX: [215, 455]
        ),

        // 7. PAVLOV WAS HERE
        LevelDef(
            number: 7,
            codeName: "pavlov",
            title: "PAVLOV WAS HERE",
            theme: .bellTower,
            hint: "Take the Bell Mallet, climb to the Belfry and shove the Bronze Bell down above the Hound, then ring it to condition a feast!",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(560, 464),
            teleportPos: Vec2(584, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L7", style: .stone) + [
                PlatformTile(id: "L7_belfry",  rect: Rect(x: 16,  y: 176, width: 256, height: 22), style: .timber),
                PlatformTile(id: "L7_mid",     rect: Rect(x: 180, y: 318, width: 176, height: 22), style: .stone),
                PlatformTile(id: "L7_bellPed", rect: Rect(x: 344, y: 380, width: 120, height: 22), style: .timber),
                PlatformTile(id: "L7_door",    rect: Rect(x: 500, y: 392, width: 24,  height: 88), style: .doorIron)
            ],
            ropes: [
                RopeDef(id: "L7_ropeL", x: 112, topY: 176, bottomY: 472)
            ],
            items: [
                ItemInstance(id: "L7_hammer", kind: .bellHammer, pos: Vec2(168, 480))
            ],
            props: [
                PropInstance(id: "L7_bell", kind: .bellMounted, pos: Vec2(246, 176), size: Vec2(42, 46), linkedId: "L7_dog"),
                PropInstance(id: "L7_dog",  kind: .dogWhippet,  pos: Vec2(438, 480), size: Vec2(46, 38), linkedId: "L7_door")
            ],
            torches: [
                LightAnchor(pos: Vec2(112, 128), radius: 205),
                LightAnchor(pos: Vec2(356, 270), radius: 205),
                LightAnchor(pos: Vec2(548, 424), radius: 190)
            ],
            skylightX: [200, 460]
        ),

        // 8. TENDER HOOKS
        LevelDef(
            number: 8,
            codeName: "tender_hooks",
            title: "TENDER HOOKS",
            theme: .clockworkSpire,
            hint: "Push the Lodestone Magnet past the Iron Ring to free it, then toss the Ring onto both Counterweight Hooks.",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(560, 148),
            teleportPos: Vec2(582, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L8", style: .brick) + [
                PlatformTile(id: "L8_topL",    rect: Rect(x: 16,  y: 176, width: 240, height: 22), style: .stone),
                PlatformTile(id: "L8_midBridge", rect: Rect(x: 248, y: 324, width: 172, height: 22), style: .timber),
                PlatformTile(id: "L8_topR",    rect: Rect(x: 416, y: 176, width: 208, height: 22), style: .stone),
                PlatformTile(id: "L8_gate",    rect: Rect(x: 500, y: 392, width: 24,  height: 88), style: .doorIron)
            ],
            ropes: [
                RopeDef(id: "L8_ropeL", x: 112, topY: 176, bottomY: 472),
                RopeDef(id: "L8_ropeR", x: 446, topY: 176, bottomY: 324)
            ],
            items: [
                ItemInstance(id: "L8_ring", kind: .metalRing, pos: Vec2(210, 176), visible: false)
            ],
            props: [
                PropInstance(id: "L8_magnet", kind: .magnetBlock, pos: Vec2(168, 176), size: Vec2(36, 36), linkedId: "L8_ring"),
                PropInstance(id: "L8_hook1",  kind: .hookSlot,    pos: Vec2(334, 240), size: Vec2(34, 42), linkedId: "L8_ropeR"),
                PropInstance(id: "L8_hook2",  kind: .hookSlot,    pos: Vec2(492, 176), size: Vec2(34, 42), linkedId: "L8_gate")
            ],
            torches: [
                LightAnchor(pos: Vec2(124, 128), radius: 200),
                LightAnchor(pos: Vec2(334, 270), radius: 200),
                LightAnchor(pos: Vec2(544, 128), radius: 195)
            ],
            skylightX: [190, 440]
        ),

        // 9. APPLESOURCE
        LevelDef(
            number: 9,
            codeName: "applesource",
            title: "APPLESOURCE",
            theme: .cathedralVault,
            hint: "Climb into the Apple Tree to shake down the Giant Apple, leap from it as Cat onto the Sliding Rope, and ride across!",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(562, 198),
            teleportPos: Vec2(580, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L9", style: .stone) + [
                PlatformTile(id: "L9_westBranch", rect: Rect(x: 16,  y: 256, width: 176, height: 22), style: .timber),
                PlatformTile(id: "L9_eastLoft",   rect: Rect(x: 454, y: 224, width: 170, height: 24), style: .stone),
                PlatformTile(id: "L9_stepApple",  rect: Rect(x: 248, y: 422, width: 52,  height: 58), style: .breakable, solid: false)
            ],
            ropes: [
                RopeDef(id: "L9_ropeTree", x: 148, topY: 168, bottomY: 472),
                RopeDef(id: "L9_ropeSlide", x: 300, topY: 112, bottomY: 274, slideMinX: 256, slideMaxX: 468)
            ],
            items: [
                ItemInstance(id: "L9_apple", kind: .apple, pos: Vec2(274, 480), visible: false)
            ],
            props: [
                PropInstance(id: "L9_tree", kind: .appleTree, pos: Vec2(96, 256), size: Vec2(68, 96), linkedId: "L9_stepApple")
            ],
            torches: [
                LightAnchor(pos: Vec2(94, 210), radius: 195),
                LightAnchor(pos: Vec2(330, 128), radius: 220),
                LightAnchor(pos: Vec2(540, 176), radius: 195)
            ],
            skylightX: [215, 455]
        ),

        // 10. HAMSTER JAM
        LevelDef(
            number: 10,
            codeName: "hamster_jam",
            title: "HAMSTER JAM",
            theme: .floodedCistern,
            hint: "Take the Tulip Bulb, release the Hanging Weight directly onto the scurrying Hamster, then plant the Bulb to grow a staircase!",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(560, 148),
            teleportPos: Vec2(582, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L10", style: .brick) + [
                PlatformTile(id: "L10_westLoft", rect: Rect(x: 16,  y: 232, width: 168, height: 22), style: .timber),
                PlatformTile(id: "L10_eastHigh", rect: Rect(x: 416, y: 176, width: 208, height: 24), style: .stone),
                PlatformTile(id: "L10_midPlat",  rect: Rect(x: 246, y: 288, width: 120, height: 20), style: .timber)
            ],
            ropes: [
                RopeDef(id: "L10_ropeW",     x: 142, topY: 152, bottomY: 472),
                RopeDef(id: "L10_tulipVine", x: 356, topY: 176, bottomY: 472, visible: false)
            ],
            items: [
                ItemInstance(id: "L10_bulb", kind: .tulipBulb, pos: Vec2(88, 232))
            ],
            props: [
                PropInstance(id: "L10_hamster", kind: .hamsterRunner, pos: Vec2(356, 480), size: Vec2(34, 26), linkedId: "L10_plot"),
                PropInstance(id: "L10_weight",  kind: .hangingWeight, pos: Vec2(356, 210), size: Vec2(36, 42), linkedId: "L10_hamster"),
                PropInstance(id: "L10_plot",    kind: .tulipPlot,     pos: Vec2(356, 480), size: Vec2(44, 26), linkedId: "L10_tulipVine")
            ],
            torches: [
                LightAnchor(pos: Vec2(94, 184), radius: 195),
                LightAnchor(pos: Vec2(356, 424), radius: 205),
                LightAnchor(pos: Vec2(534, 128), radius: 195)
            ],
            skylightX: [185, 445]
        ),

        // 11. FOLLOW-ME
        LevelDef(
            number: 11,
            codeName: "follow_me",
            title: "FOLLOW-ME",
            theme: .alchemistCellar,
            hint: "Fetch the Banana, then hold it near the right-side Pulley so the Baboon yanks the rope and lifts the Iron Portcullis.",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(560, 464),
            teleportPos: Vec2(582, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L11", style: .stone) + [
                PlatformTile(id: "L11_loftW",   rect: Rect(x: 16,  y: 232, width: 176, height: 22), style: .timber),
                PlatformTile(id: "L11_loftM",   rect: Rect(x: 248, y: 268, width: 168, height: 22), style: .stone),
                PlatformTile(id: "L11_vault",   rect: Rect(x: 492, y: 380, width: 132, height: 22), style: .stone),
                PlatformTile(id: "L11_door",    rect: Rect(x: 492, y: 402, width: 22,  height: 78), style: .doorIron)
            ],
            ropes: [
                RopeDef(id: "L11_ropeW",  x: 146, topY: 232, bottomY: 472),
                RopeDef(id: "L11_pulley", x: 356, topY: 24,  bottomY: 268)
            ],
            items: [
                ItemInstance(id: "L11_banana", kind: .banana, pos: Vec2(68, 232))
            ],
            props: [
                PropInstance(id: "L11_baboon", kind: .baboonKeeper, pos: Vec2(332, 268), size: Vec2(46, 48), linkedId: "L11_door")
            ],
            torches: [
                LightAnchor(pos: Vec2(94, 184), radius: 195),
                LightAnchor(pos: Vec2(332, 218), radius: 205),
                LightAnchor(pos: Vec2(548, 424), radius: 195)
            ],
            skylightX: [190, 450]
        ),

        // 12. BABOONACY
        LevelDef(
            number: 12,
            codeName: "baboonacy",
            title: "BABOONACY",
            theme: .alchemistCellar,
            hint: "Scale the upper girders as Monkey, carry the heavy Iron Cannonball above the Cracked Vault Roof, and smash through!",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(544, 464),
            teleportPos: Vec2(580, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L12", style: .brick) + [
                PlatformTile(id: "L12_westMid",   rect: Rect(x: 16,  y: 320, width: 176, height: 22), style: .timber),
                PlatformTile(id: "L12_topW",      rect: Rect(x: 16,  y: 168, width: 204, height: 22), style: .stone),
                PlatformTile(id: "L12_vaultW",    rect: Rect(x: 424, y: 364, width: 22,  height: 116), style: .brick),
                PlatformTile(id: "L12_vaultCapL", rect: Rect(x: 446, y: 364, width: 32,  height: 22), style: .stone),
                PlatformTile(id: "L12_crack",     rect: Rect(x: 478, y: 364, width: 92,  height: 22), style: .breakable),
                PlatformTile(id: "L12_vaultCapR", rect: Rect(x: 570, y: 364, width: 54,  height: 22), style: .stone)
            ],
            ropes: [
                RopeDef(id: "L12_ropeW", x: 152, topY: 168, bottomY: 472),
                RopeDef(id: "L12_ropeM", x: 356, topY: 168, bottomY: 364)
            ],
            items: [
                ItemInstance(id: "L12_ball", kind: .cannonball, pos: Vec2(74, 168))
            ],
            props: [
                PropInstance(id: "L12_baboon", kind: .baboonKeeper, pos: Vec2(310, 480), size: Vec2(46, 48))
            ],
            torches: [
                LightAnchor(pos: Vec2(94, 120), radius: 195),
                LightAnchor(pos: Vec2(356, 270), radius: 205),
                LightAnchor(pos: Vec2(520, 424), radius: 195)
            ],
            skylightX: [185, 450]
        ),

        // 13. SEE-SWORD
        LevelDef(
            number: 13,
            codeName: "see_sword",
            title: "SEE-SWORD",
            theme: .cathedralVault,
            hint: "Place yourself onto the weighted end of the Catapult Seesaw as Cat or drop Weight on it to vault high to the Shrine!",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(552, 134),
            teleportPos: Vec2(582, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L13", style: .stone) + [
                PlatformTile(id: "L13_shrine", rect: Rect(x: 442, y: 164, width: 182, height: 24), style: .stone),
                PlatformTile(id: "L13_midW",   rect: Rect(x: 16,  y: 268, width: 168, height: 22), style: .timber),
                PlatformTile(id: "L13_ledgeM", rect: Rect(x: 240, y: 312, width: 112, height: 20), style: .timber)
            ],
            ropes: [
                RopeDef(id: "L13_ropeE", x: 520, topY: 164, bottomY: 472, visible: true)
            ],
            items: [
                ItemInstance(id: "L13_ball", kind: .cannonball, pos: Vec2(74, 268))
            ],
            props: [
                PropInstance(id: "L13_seesaw", kind: .seesawCatapult, pos: Vec2(280, 480), size: Vec2(130, 34))
            ],
            torches: [
                LightAnchor(pos: Vec2(96, 220), radius: 195),
                LightAnchor(pos: Vec2(280, 410), radius: 205),
                LightAnchor(pos: Vec2(534, 118), radius: 195)
            ],
            skylightX: [195, 445]
        ),

        // 14. DUCK EGG BLUES
        LevelDef(
            number: 14,
            codeName: "duck_egg_blues",
            title: "DUCK EGG BLUES",
            theme: .floodedCistern,
            hint: "Seek the Golden Egg Relic to unlock Imogen's winged Duck Form (Press 4), then soar above the Cistern Vault!",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(320, 112),
            teleportPos: Vec2(578, 480),
            allowedForms: [.wizard, .cat, .monkey, .duck],
            platforms: walls(prefix: "L14", style: .brick) + [
                PlatformTile(id: "L14_eggPed",   rect: Rect(x: 16,  y: 356, width: 170, height: 22), style: .timber),
                PlatformTile(id: "L14_highIsle", rect: Rect(x: 248, y: 144, width: 144, height: 24), style: .stone),
                PlatformTile(id: "L14_divWall",  rect: Rect(x: 454, y: 204, width: 24,  height: 276), style: .brick)
            ],
            ropes: [
                RopeDef(id: "L14_ropeL", x: 146, topY: 356, bottomY: 472)
            ],
            items: [],
            props: [
                PropInstance(id: "L14_egg", kind: .eggRelic, pos: Vec2(78, 356), size: Vec2(30, 36))
            ],
            torches: [
                LightAnchor(pos: Vec2(94, 306), radius: 195),
                LightAnchor(pos: Vec2(320, 96), radius: 215, r: 0.48, g: 0.90, b: 1.0),
                LightAnchor(pos: Vec2(552, 424), radius: 195)
            ],
            skylightX: [195, 450]
        ),

        // 15. FIREWORKS
        LevelDef(
            number: 15,
            codeName: "fireworks",
            title: "FIREWORKS",
            theme: .clockworkSpire,
            hint: "Light the Wax Taper at the glowing Brazier, plant the Firework beneath the Overhead Latch, and blast open the Chamber!",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(560, 464),
            teleportPos: Vec2(582, 480),
            allowedForms: [.wizard, .cat, .monkey],
            platforms: walls(prefix: "L15", style: .stone) + [
                PlatformTile(id: "L15_westLoft", rect: Rect(x: 16,  y: 312, width: 180, height: 22), style: .timber),
                PlatformTile(id: "L15_highMid",  rect: Rect(x: 244, y: 176, width: 176, height: 22), style: .stone),
                PlatformTile(id: "L15_vault",    rect: Rect(x: 492, y: 384, width: 132, height: 22), style: .brick),
                PlatformTile(id: "L15_door",     rect: Rect(x: 492, y: 406, width: 24,  height: 74), style: .doorIron)
            ],
            ropes: [
                RopeDef(id: "L15_ropeW", x: 152, topY: 176, bottomY: 472)
            ],
            items: [
                ItemInstance(id: "L15_taper",    kind: .taperUnlit, pos: Vec2(74, 312)),
                ItemInstance(id: "L15_firework", kind: .firework,   pos: Vec2(344, 176))
            ],
            props: [
                PropInstance(id: "L15_brazier", kind: .brazier,    pos: Vec2(210, 480), size: Vec2(34, 42)),
                PropInstance(id: "L15_latch",   kind: .fuseSocket, pos: Vec2(332, 176), size: Vec2(42, 30), linkedId: "L15_door")
            ],
            torches: [
                LightAnchor(pos: Vec2(210, 444), radius: 220, r: 1.0, g: 0.56, b: 0.20),
                LightAnchor(pos: Vec2(332, 128), radius: 205),
                LightAnchor(pos: Vec2(548, 424), radius: 195)
            ],
            skylightX: [185, 445]
        ),

        // 16. TIME FLIES (Finale)
        LevelDef(
            number: 16,
            codeName: "time_flies",
            title: "TIME FLIES",
            theme: .clockworkSpire,
            hint: "Final Trial: Claim the Chronometer to freeze the Clockwork Gates open, leap as Cat across the spire, and escape!",
            spawnPos: Vec2(68, 480),
            spellPos: Vec2(560, 148),
            teleportPos: Vec2(582, 480),
            allowedForms: [.wizard, .cat, .monkey, .duck],
            platforms: walls(prefix: "L16", style: .brick) + [
                PlatformTile(id: "L16_lowM",    rect: Rect(x: 204, y: 396, width: 150, height: 22), style: .timber),
                PlatformTile(id: "L16_midW",    rect: Rect(x: 16,  y: 232, width: 160, height: 22), style: .stone),
                PlatformTile(id: "L16_topE",    rect: Rect(x: 420, y: 176, width: 204, height: 24), style: .stone),
                PlatformTile(id: "L16_gate1",   rect: Rect(x: 344, y: 276, width: 22,  height: 120), style: .timedGate, cyclePeriod: 3.4, cycleOffset: 0.0),
                PlatformTile(id: "L16_gate2",   rect: Rect(x: 492, y: 392, width: 22,  height: 88),  style: .timedGate, cyclePeriod: 3.4, cycleOffset: 0.8)
            ],
            ropes: [
                RopeDef(id: "L16_ropeW", x: 146, topY: 176, bottomY: 472),
                RopeDef(id: "L16_ropeM", x: 392, topY: 176, bottomY: 396)
            ],
            items: [
                ItemInstance(id: "L16_watch", kind: .pocketWatch, pos: Vec2(78, 232))
            ],
            props: [
                PropInstance(id: "L16_clock", kind: .clockMechanism, pos: Vec2(280, 480), size: Vec2(38, 44))
            ],
            torches: [
                LightAnchor(pos: Vec2(94, 184), radius: 200),
                LightAnchor(pos: Vec2(280, 316), radius: 210, r: 0.55, g: 0.85, b: 1.0),
                LightAnchor(pos: Vec2(548, 128), radius: 210)
            ],
            skylightX: [195, 455]
        )
    ]

    public static func level(_ number: Int) -> LevelDef {
        let clamped = max(1, min(allLevels.count, number))
        return allLevels[clamped - 1]
    }
}
