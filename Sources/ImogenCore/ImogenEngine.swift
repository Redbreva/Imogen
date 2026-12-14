import Foundation

public final class ImogenEngine {
    public let progress: ProgressStore

    public private(set) var phase: GamePhase = .title
    public private(set) var levelOrder: [Int] = Array(1...16)
    public private(set) var questIndex: Int = 0
    public private(set) var shuffledMode: Bool = false

    public private(set) var currentLevelDef: LevelDef = LevelData.level(1)
    public private(set) var platforms: [PlatformTile] = []
    public private(set) var ropes: [RopeDef] = []
    public private(set) var items: [ItemInstance] = []
    public private(set) var props: [PropInstance] = []
    public private(set) var projectiles: [Projectile] = []
    public private(set) var torches: [LightAnchor] = []

    public private(set) var player: PlayerState = PlayerState(pos: Vec2(72, 480))
    public private(set) var spellCollected: Bool = false
    public private(set) var changesRemaining: Int = ImogenConfig.initialChanges
    public private(set) var levelEntryChanges: Int = ImogenConfig.initialChanges
    public private(set) var duckUnlocked: Bool = false

    public private(set) var levelTime: Double = 0
    public private(set) var totalQuestTime: Double = 0
    public private(set) var clockFreezeTimer: Double = 0
    public private(set) var statusBannerText: String = ""
    public private(set) var statusBannerTimer: Double = 0
    public private(set) var screenShake: Float = 0

    public private(set) var unlockedLevels: Set<Int> = Set(1...16)
    public private(set) var events: [GameEvent] = []

    private var prevJumpHeld: Bool = false
    private var prevUsePressed: Bool = false
    private var footstepAccum: Double = 0
    private var worldClock: Double = 0

    public init(progress: ProgressStore = ProgressStore()) {
        self.progress = progress
        loadLevel(number: 1, keepPhase: .title)
    }

    public func consumeEvents() -> [GameEvent] {
        let out = events
        events.removeAll(keepingCapacity: true)
        return out
    }

    public func startNewQuest(shuffled: Bool = false, startLevel: Int = 1) {
        self.shuffledMode = shuffled
        if shuffled {
            var pool = Array(1...15)
            pool.shuffle()
            pool.append(16) // Time Flies always serves as the classic finale
            levelOrder = pool
            questIndex = 0
        } else {
            levelOrder = Array(1...16)
            questIndex = max(0, min(15, startLevel - 1))
        }
        changesRemaining = ImogenConfig.initialChanges
        totalQuestTime = 0
        loadLevel(number: levelOrder[questIndex], keepPhase: .levelIntro(timer: 1.5))
    }

    public func jumpToLevel(_ number: Int, playingImmediately: Bool = false) {
        shuffledMode = false
        levelOrder = Array(1...16)
        questIndex = max(0, min(15, number - 1))
        if changesRemaining <= 0 { changesRemaining = ImogenConfig.initialChanges }
        loadLevel(number: levelOrder[questIndex], keepPhase: playingImmediately ? .playing : .levelIntro(timer: 1.5))
    }

    public func returnToTitle() {
        shuffledMode = false
        levelOrder = Array(1...16)
        questIndex = 0
        changesRemaining = ImogenConfig.initialChanges
        totalQuestTime = 0
        loadLevel(number: 1, keepPhase: .title)
        clearStatusBanner()
    }

    public func restartCurrentLevel() {
        changesRemaining = max(1, levelEntryChanges)
        loadLevel(number: currentLevelDef.number, keepPhase: .playing)
        setStatus("ROOM RESET — CHANGES RESTORED TO \(changesRemaining)", duration: 2.0)
    }

    public static let bbcPasswords: [(code: String, password: String, levelNumber: Int)] = [
        ("A", "BALLOONACY", 1),
        ("B", "DRIPPING-STUFF", 2),
        ("C", "SEE-SWORD", 13),
        ("D", "GNU-PROBLEM", 6),
        ("E", "WHIP-IT", 3),
        ("F", "SAXOPHOBIA", 4),
        ("G", "DOWN-AND-OUT", 5),
        ("H", "FOLLOW-ME", 11),
        ("I", "DUCK-EGG-BLUES", 14),
        ("J", "PAVLOV-WAS-HERE", 7),
        ("K", "TENDER-HOOKS", 8),
        ("L", "BABBOONACY", 12),
        ("M", "APPLESOURCE", 9),
        ("N", "HAMSTER-JAM", 10),
        ("O", "FIRE-WORKS", 15),
        ("P", "TIME-FLIES", 16)
    ]

    public static func passwordEntry(forLevel number: Int) -> (code: String, password: String, levelNumber: Int) {
        bbcPasswords.first(where: { $0.levelNumber == number }) ?? bbcPasswords[0]
    }

    public static func levelNumber(forPassword raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if trimmed.isEmpty { return nil }
        if let num = Int(trimmed), (1...LevelData.allLevels.count).contains(num) {
            return num
        }
        let clean = trimmed.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        for entry in bbcPasswords {
            if trimmed == entry.code { return entry.levelNumber }
            let target = entry.password.replacingOccurrences(of: "-", with: "")
            if clean == target { return entry.levelNumber }
        }
        if clean == "BABOONACY" { return 12 }
        return nil
    }

    public func setHintStatus() {
        let entry = Self.passwordEntry(forLevel: currentLevelDef.number)
        setStatus("[\(entry.code): \(entry.password)] \(currentLevelDef.hint)", duration: 8.0)
    }

    public func clearStatusBanner() {
        statusBannerText = ""
        statusBannerTimer = 0
    }

    public func setStatusBanner(_ msg: String, duration: Double = 3.2) {
        setStatus(msg, duration: duration)
    }

    public func saveCheckpoint() {
        progress.saveCheckpoint(
            levelNumber: currentLevelDef.number,
            changesRemaining: changesRemaining,
            duckUnlocked: duckUnlocked
        )
        let entry = Self.passwordEntry(forLevel: currentLevelDef.number)
        setStatus("SAVED: \(currentLevelDef.title) [\(entry.code)] (\(changesRemaining) CHANGES)", duration: 3.0)
    }

    @discardableResult
    public func loadCheckpoint() -> Bool {
        guard let savedLevel = progress.data.savedLevelNumber else {
            setStatus("NO SAVED POSITION YET — CLICK DISC OR PRESS CMD+S TO SAVE", duration: 3.0)
            return false
        }
        changesRemaining = max(1, progress.data.savedChangesRemaining ?? ImogenConfig.initialChanges)
        loadLevel(number: savedLevel, keepPhase: .playing)
        if progress.data.savedDuckUnlocked == true {
            duckUnlocked = true
        }
        setStatus("LOADED: \(currentLevelDef.title) (\(changesRemaining) CHANGES)", duration: 3.0)
        return true
    }

    private func setStatus(_ msg: String, duration: Double = 2.6) {
        statusBannerText = msg
        statusBannerTimer = duration
    }

    private func loadLevel(number: Int, keepPhase: GamePhase) {
        let def = LevelData.level(number)
        currentLevelDef = def
        platforms = def.platforms
        ropes = def.ropes
        items = def.items
        props = def.props
        torches = def.torches
        projectiles = []
        spellCollected = false
        clockFreezeTimer = 0
        levelTime = 0
        levelEntryChanges = changesRemaining
        duckUnlocked = def.allowedForms.contains(.duck) && def.props.allSatisfy { $0.kind != .eggRelic }
        player = PlayerState(pos: def.spawnPos, form: .wizard, onGround: true)
        phase = keepPhase
        statusBannerText = def.title
        statusBannerTimer = 2.0
    }

    public func update(dt: Double, input: InputState) {
        let step = min(dt, 1.0 / 30.0)
        worldClock += step
        if statusBannerTimer > 0 { statusBannerTimer = max(0, statusBannerTimer - step) }
        if screenShake > 0 { screenShake = max(0, screenShake - Float(step) * 3.0) }

        switch phase {
        case .title, .gameOver, .victory:
            return

        case .levelIntro(let t):
            let rem = t - step
            if rem <= 0 {
                phase = .playing
            } else {
                phase = .levelIntro(timer: rem)
            }
            return

        case .levelComplete(let t):
            let rem = t - step
            if rem <= 0 {
                advanceAfterLevelClear()
            } else {
                phase = .levelComplete(timer: rem)
            }
            return

        case .playing:
            break
        }

        if input.restartPressed {
            restartCurrentLevel()
            return
        }

        levelTime += step
        totalQuestTime += step
        if clockFreezeTimer > 0 { clockFreezeTimer = max(0, clockFreezeTimer - step) }
        if player.castTimer > 0 { player.castTimer = max(0, player.castTimer - step) }
        if player.flapTimer > 0 { player.flapTimer = max(0, player.flapTimer - step) }

        handleMorph(input)
        updatePropsAndTimedGates(step)
        updateMovementAndPhysics(step, input)
        updateProjectiles(step)
        handlePickupDropAndUse(input)
        checkSpellAndTeleport()

        prevJumpHeld = input.jumpHeld
        prevUsePressed = input.usePressed
    }

    private func advanceAfterLevelClear() {
        let used = max(0, levelEntryChanges - changesRemaining)
        progress.recordLevelClear(levelNumber: currentLevelDef.number, changesUsed: used, timeSeconds: levelTime)
        if questIndex + 1 < levelOrder.count {
            questIndex += 1
            loadLevel(number: levelOrder[questIndex], keepPhase: .levelIntro(timer: 1.5))
        } else {
            progress.recordQuestScore(
                initials: "IMG",
                levelsCleared: levelOrder.count,
                changesRemaining: changesRemaining,
                totalTimeSeconds: totalQuestTime
            )
            phase = .victory
        }
    }

    // MARK: - Shape Shifting (Finite 150 Pool)

    public func availableForms() -> [ImogenForm] {
        currentLevelDef.allowedForms.filter { form in
            if form == .duck { return duckUnlocked }
            return true
        }
    }

    private func handleMorph(_ input: InputState) {
        var desired = input.morphTo
        if desired == nil && input.cycleForm {
            let forms = availableForms()
            if let idx = forms.firstIndex(of: player.form) {
                desired = forms[(idx + 1) % forms.count]
            }
        }
        guard let target = desired, target != player.form else { return }
        let forms = availableForms()
        guard forms.contains(target) else {
            events.append(.emptyFail)
            setStatus("DUCK FORM LOCKED — FIND THE GOLDEN EGG RELIC!", duration: 2.0)
            return
        }
        guard changesRemaining > 0 else {
            events.append(.emptyFail)
            setStatus("NO TRANSFORMATIONS REMAINING — PRESS R TO RESET ROOM", duration: 2.5)
            return
        }

        // Drop carried item onto floor cleanly when shifting out of Wizard
        if player.form == .wizard, let held = player.carrying {
            dropItem(held, at: player.pos)
            player.carrying = nil
        }

        changesRemaining -= 1
        player.form = target
        if !target.canClimbRopes {
            player.onRopeId = nil
        }
        events.append(.morph(target, pos: player.pos))
    }

    private func dropItem(_ kind: ItemKind, at pos: Vec2) {
        if let idx = items.firstIndex(where: { $0.kind == kind && $0.collected }) {
            items[idx].collected = false
            items[idx].visible = true
            items[idx].pos = Vec2(pos.x, pos.y)
        } else {
            items.append(ItemInstance(id: "dropped_\(kind.rawValue)_\(Int(levelTime * 100))",
                                      kind: kind, pos: Vec2(pos.x, pos.y)))
        }
        events.append(.drop(kind))
    }

    // MARK: - Movement, Rope Climbing & AABB Collision

    private func isPlatformActive(_ p: PlatformTile) -> Bool {
        if !p.solid { return false }
        if p.style == .timedGate && p.cyclePeriod > 0 {
            if clockFreezeTimer > 0 { return false } // Pocket watch holds timed gates open!
            let phaseT = (levelTime + p.cycleOffset).truncatingRemainder(dividingBy: p.cyclePeriod)
            return phaseT < (p.cyclePeriod * 0.55)
        }
        return true
    }

    private func updateMovementAndPhysics(_ dt: Double, _ input: InputState) {
        var moveX = 0.0
        if input.left { moveX -= 1.0; player.facing = .left }
        if input.right { moveX += 1.0; player.facing = .right }

        // Check rope latching for Monkey form
        if player.form.canClimbRopes {
            if let rid = player.onRopeId, let rIdx = ropes.firstIndex(where: { $0.id == rid && $0.visible }) {
                var rope = ropes[rIdx]
                // Sliding pulley rope support (Applesource / Gnu Problem)
                if rope.slideMaxX > rope.slideMinX && moveX != 0 {
                    let nextX = max(rope.slideMinX, min(rope.slideMaxX, rope.x + moveX * 92.0 * dt))
                    rope.x = nextX
                    ropes[rIdx] = rope
                }
                player.pos.x = rope.x
                player.vel = .zero
                var climbY = 0.0
                if input.up { climbY -= 1.0 }
                if input.down { climbY += 1.0 }

                let topPlatform = platforms.first(where: {
                    isPlatformActive($0) &&
                    abs($0.rect.minY - rope.topY) <= 8.0 &&
                    rope.x >= $0.rect.minX - 18.0 && rope.x <= $0.rect.maxX + 18.0
                })
                let minClimbY = (topPlatform != nil) ? rope.topY : min(rope.bottomY, rope.topY + 42.0)
                player.pos.y = max(minClimbY, min(rope.bottomY, player.pos.y + climbY * 136.0 * dt))
                player.climbCycle += abs(climbY) * dt * 6.0

                // Auto-mantle onto the top ledge instead of hanging above the platform in climb pose
                if let plat = topPlatform, climbY < 0, player.pos.y <= plat.rect.minY + 1.0 {
                    player.pos.y = plat.rect.minY
                    player.onRopeId = nil
                    player.onGround = true
                    player.vel = .zero
                    return
                }

                // Step off horizontally from fixed rope, or leap off rope!
                if input.jumpPressed {
                    player.onRopeId = nil
                    player.vel.y = -player.form.jumpSpeed * 0.92
                    player.vel.x = moveX * player.form.moveSpeed * 1.08
                    events.append(.jump(player.form))
                } else if (moveX != 0 && rope.slideMaxX <= rope.slideMinX) &&
                          (player.pos.y <= minClimbY + 10 || player.pos.y >= rope.bottomY - 8) {
                    player.onRopeId = nil
                    player.pos.x += moveX * 14.0
                }
                return
            } else if input.up || input.down {
                let pRect = player.rect
                if let rope = ropes.first(where: { r in
                    guard r.visible, abs(player.pos.x - r.x) <= 22.0,
                          pRect.minY <= r.bottomY && pRect.maxY >= r.topY else { return false }
                    if input.up && player.pos.y > r.topY + 6.0 { return true }
                    if input.down && player.pos.y < r.bottomY - 6.0 { return true }
                    return false
                }) {
                    player.onRopeId = rope.id
                    player.pos.x = rope.x
                    player.vel = .zero
                    player.onGround = false
                    return
                }
            }
        } else {
            player.onRopeId = nil
        }

        // Standard horizontal speed (Cat keeps brisk airborne chasm-leap velocity while grounded stride stays unhurried) + jump/flight
        let horizSpeed = player.onGround ? player.form.moveSpeed : player.form.airMoveSpeed
        player.vel.x = moveX * horizSpeed

        if player.form.canFly {
            if input.jumpPressed {
                player.vel.y = -player.form.jumpSpeed
                player.flapTimer = 0.22
                events.append(.jump(.duck))
            }
            player.vel.y = min(220.0, player.vel.y + ImogenConfig.gravity * 0.56 * dt)
        } else {
            if input.jumpPressed && player.onGround {
                player.vel.y = -player.form.jumpSpeed
                player.onGround = false
                events.append(.jump(player.form))
            }
            player.vel.y = min(640.0, player.vel.y + ImogenConfig.gravity * dt)
        }

        // Move X and resolve solid walls/doors
        let startX = player.pos.x
        let size = player.form.hitSize
        player.pos.x += player.vel.x * dt
        var box = player.rect
        for p in platforms where isPlatformActive(p) {
            if box.intersects(p.rect) {
                if player.vel.x > 0 {
                    player.pos.x = p.rect.minX - size.x * 0.5
                } else if player.vel.x < 0 {
                    player.pos.x = p.rect.maxX + size.x * 0.5
                }
                player.vel.x = 0
                box = player.rect
            }
        }
        // Solid guard dogs / baby obstacles block passage if active
        for prop in props where isPropSolidObstacle(prop) {
            if box.intersects(prop.rect) {
                if player.vel.x > 0 {
                    player.pos.x = prop.rect.minX - size.x * 0.5
                } else if player.vel.x < 0 {
                    player.pos.x = prop.rect.maxX + size.x * 0.5
                }
                player.vel.x = 0
                box = player.rect
            }
        }

        // Move Y and resolve floor/ceiling
        player.pos.y += player.vel.y * dt
        player.onGround = false
        box = player.rect
        for p in platforms where isPlatformActive(p) {
            if box.intersects(p.rect) {
                if player.vel.y >= 0 {
                    player.pos.y = p.rect.minY
                    player.vel.y = 0
                    player.onGround = true
                    handleSteppedOnTile(p)
                } else if player.vel.y < 0 {
                    player.pos.y = p.rect.maxY + size.y
                    player.vel.y = 0
                }
                box = player.rect
            }
        }

        // Clamp within screen safety
        player.pos.x = max(16 + size.x * 0.5, min(ImogenConfig.worldWidth - 16 - size.x * 0.5, player.pos.x))
        player.pos.y = max(24 + size.y, min(ImogenConfig.worldHeight, player.pos.y))

        // Footstep rhythm & Seesaw catapult bounce!
        let movedX = abs(player.pos.x - startX)
        if player.onGround && movedX > 0.05 {
            if player.form == .cat {
                // Lock 8-frame gait directly to ~68px two-step stride length to prevent paw sliding
                player.walkCycle += movedX / 8.5
            } else if player.form == .wizard {
                // Lock 6-frame bipedal gait to ~126px two-step stride (~6.3 fps / ~0.48s per step at 132 px/s)
                player.walkCycle += movedX / 21.0
            } else {
                player.walkCycle += dt * 7.0
            }
            footstepAccum += dt
            let stepInterval = switch player.form {
            case .cat: 0.28
            case .wizard: 0.48
            default: 0.34
            }
            if footstepAccum >= stepInterval {
                footstepAccum = 0
                events.append(.footstep(player.form))
            }
        }

        // Level-specific passive triggers (Duck Egg pickup, Saxophobia trapdoor, See-Sword launch, Pavlov bell nudge)
        checkPassiveTriggers()
    }

    private func isPropSolidObstacle(_ prop: PropInstance) -> Bool {
        switch prop.kind {
        case .dogWhippet:
            return prop.state < 3 // retreated >= 3 clears the path
        case .babyObstacle:
            return prop.state == 0
        default:
            return false
        }
    }

    private func handleSteppedOnTile(_ tile: PlatformTile) {
        // Level 4: Saxophobia — heavy Wizard carrying Brass Horn springs the trapdoor open!
        if tile.id == "L4_trapdoor" && tile.solid && player.form == .wizard && player.carrying == .saxophone {
            if let idx = platforms.firstIndex(where: { $0.id == "L4_trapdoor" }) {
                platforms[idx].solid = false
                events.append(.gateOpen(Vec2(tile.rect.midX, tile.rect.midY)))
                setStatus("TRAPDOOR SPRUNG OPEN!", duration: 2.0)
            }
        }
    }

    private func checkPassiveTriggers() {
        let pBox = player.rect
        for idx in props.indices {
            switch props[idx].kind {
            case .eggRelic where props[idx].state == 0:
                if pBox.intersects(props[idx].rect) {
                    props[idx].state = 1
                    duckUnlocked = true
                    events.append(.spellCollect(props[idx].pos))
                    setStatus("DUCK FORM AWAKENED — PRESS 4 TO FLY!", duration: 3.0)
                }

            case .seesawCatapult:
                // Jumping onto left launch end while cannonball sits on catapult OR cat pounces on fulcrum launches up!
                let ss = props[idx]
                let launchZone = Rect(x: ss.pos.x - 62, y: ss.pos.y - 36, width: 124, height: 38)
                if pBox.intersects(launchZone) && (player.vel.y >= 0) && (ss.state == 1 || player.form == .cat) {
                    if abs(player.pos.x - (ss.pos.x + 28)) < 42 && (ss.state == 1 || abs(player.vel.x) > 10) {
                        player.vel.y = -670.0
                        player.vel.x = Double(player.facing.rawValue) * 145.0
                        player.onGround = false
                        events.append(.jump(.cat))
                        setStatus("CATAPULT LAUNCH!", duration: 1.5)
                    }
                }

            case .bellMounted where props[idx].state == 0:
                // Level 7: Stepping into hanging belfry bell nudges it onto pedestal below
                if pBox.intersects(props[idx].rect) {
                    props[idx].state = 1
                    props[idx].pos = Vec2(404, 380)
                    events.append(.bellToll(props[idx].pos))
                    setStatus("THE BRONZE BELL CRASHES ONTO THE PEDESTAL!", duration: 2.2)
                }

            case .magnetBlock where props[idx].state == 0:
                // Level 8: Walking into magnet releases iron ring
                if pBox.intersects(props[idx].rect) {
                    props[idx].state = 1
                    props[idx].pos.x -= 44
                    if let rIdx = items.firstIndex(where: { $0.id == props[idx].linkedId }) {
                        items[rIdx].visible = true
                    }
                    events.append(.magnetClank(props[idx].pos))
                    setStatus("LODESTONE SHIFTED — IRON RING FREED!", duration: 2.2)
                }

            case .appleTree where props[idx].state == 0:
                // Level 9: Monkey/Wizard climbing into tree shakes giant apple down as step platform
                if pBox.intersects(props[idx].rect) {
                    props[idx].state = 1
                    if let pIdx = platforms.firstIndex(where: { $0.id == props[idx].linkedId }) {
                        platforms[pIdx].solid = true
                    }
                    if let aIdx = items.firstIndex(where: { $0.kind == .apple }) {
                        items[aIdx].visible = true
                    }
                    events.append(.growth(props[idx].pos))
                    setStatus("GIANT APPLE DROPPED INTO THE PIT — USE IT AS A STEP!", duration: 2.4)
                }

            default:
                break
            }
        }
    }

    private func updatePropsAndTimedGates(_ dt: Double) {
        for idx in props.indices {
            switch props[idx].kind {
            case .hamsterRunner where props[idx].state == 0:
                // Patrols back and forth beneath the hanging weight
                var x = props[idx].pos.x + Double(props[idx].facing.rawValue) * 86.0 * dt
                if x < 280 { x = 280; props[idx].facing = .right }
                if x > 432 { x = 432; props[idx].facing = .left }
                props[idx].pos.x = x

            case .hangingWeight where props[idx].state == 1:
                // Falling weight
                props[idx].pos.y += 420.0 * dt
                if let hIdx = props.firstIndex(where: { $0.kind == .hamsterRunner && $0.state == 0 }),
                   props[idx].rect.intersects(props[hIdx].rect) {
                    props[hIdx].state = 1 // Squashed into fertilizer!
                    if let pIdx = props.firstIndex(where: { $0.kind == .tulipPlot }) {
                        props[pIdx].state = 1 // Fertilized!
                    }
                    events.append(.magnetClank(props[hIdx].pos))
                    setStatus("BULLSEYE! NOW PLANT THE TULIP BULB IN THE FERTILIZED BED!", duration: 2.8)
                }
                if props[idx].pos.y >= 480 {
                    props[idx].pos.y = 480
                    if props.contains(where: { $0.kind == .hamsterRunner && $0.state == 0 }) {
                        // Missed hamster — reset weight up after brief beat
                        props[idx].state = 2
                        props[idx].timer = 0.8
                    } else {
                        props[idx].state = 3
                    }
                }

            case .hangingWeight where props[idx].state == 2:
                props[idx].timer -= dt
                if props[idx].timer <= 0 {
                    props[idx].state = 0
                    props[idx].pos.y = 210
                    setStatus("WEIGHT RESET — TIME THE PULL CAREFULLY!", duration: 1.8)
                }

            default:
                break
            }
        }
    }

    // MARK: - Projectiles (Bow Arrow, Flint Pistol Bullet, Iron Ring Toss, Firework)

    private func updateProjectiles(_ dt: Double) {
        for i in projectiles.indices where projectiles[i].alive {
            projectiles[i].age += dt
            projectiles[i].pos = projectiles[i].pos + projectiles[i].vel * dt
            if projectiles[i].kind == .ring {
                projectiles[i].vel.y += 420.0 * dt
            }
            let p = projectiles[i].pos
            let pRect = Rect(x: p.x - 8, y: p.y - 8, width: 16, height: 16)

            // Check wall collision
            if p.x < 16 || p.x > ImogenConfig.worldWidth - 16 || p.y < 24 || p.y > ImogenConfig.worldHeight - 16 {
                projectiles[i].alive = false
                continue
            }

            // Check prop hits
            for j in props.indices {
                guard pRect.intersects(props[j].rect) else { continue }
                switch (projectiles[i].kind, props[j].kind) {
                case (.arrow, .balloonChair) where props[j].state == 0:
                    props[j].state = 1
                    projectiles[i].alive = false
                    events.append(.balloonPop(props[j].pos))
                    setStatus("BALLOON POPPED!", duration: 1.8)

                case (.arrow, .babyObstacle) where props[j].state == 0:
                    props[j].state = 1
                    openLinkedDoor(props[j].linkedId)
                    projectiles[i].alive = false
                    events.append(.popOrHit(props[j].pos))
                    setStatus("PATH CLEARED! CLAIM THE SPELL FRAGMENT!", duration: 2.2)

                case (.bullet, .babyObstacle) where props[j].state == 0:
                    props[j].state = 1
                    projectiles[i].alive = false
                    events.append(.balloonPop(props[j].pos))
                    setStatus("GUARDIAN DISPERSED!", duration: 1.8)

                case (.bullet, .signGnu) where props[j].state == 0:
                    props[j].state = 1
                    projectiles[i].alive = false
                    events.append(.magnetClank(props[j].pos))
                    setStatus("'NO CLIMBING' SIGN BLASTED ASIDE!", duration: 2.2)

                case (.ring, .hookSlot) where props[j].state == 0:
                    props[j].state = 1
                    projectiles[i].alive = false
                    events.append(.magnetClank(props[j].pos))
                    let link = props[j].linkedId
                    if let rIdx = ropes.firstIndex(where: { $0.id == link }) {
                        ropes[rIdx].visible = true
                    } else {
                        openLinkedDoor(link)
                    }
                    // Give metal ring back after hook 1 opens bridge so hook 2 can be triggered
                    if props[j].id == "L8_hook1" {
                        player.carrying = .metalRing
                        setStatus("LOWER COUNTERWEIGHT TRIGGERED! RING RECOVERED — HOOK THE UPPER LATCH!", duration: 2.6)
                    } else {
                        setStatus("GATE COUNTERWEIGHT ENGAGED — PORTCULLIS OPENED!", duration: 2.5)
                    }

                case (.firework, .fuseSocket) where props[j].state == 0:
                    props[j].state = 1
                    projectiles[i].alive = false
                    openLinkedDoor(props[j].linkedId)
                    screenShake = 0.85
                    events.append(.explosion(props[j].pos))
                    setStatus("SKYWARD BLAST! VAULT GATE UNLOCKED!", duration: 2.6)

                default:
                    break
                }
            }
        }
        projectiles.removeAll { !$0.alive }
    }

    private func openLinkedDoor(_ id: String) {
        guard !id.isEmpty else { return }
        if let idx = platforms.firstIndex(where: { $0.id == id }) {
            platforms[idx].solid = false
            events.append(.gateOpen(Vec2(platforms[idx].rect.midX, platforms[idx].rect.midY)))
        }
    }

    // MARK: - Pickup, Drop & Use Interactions

    private func handlePickupDropAndUse(_ input: InputState) {
        if input.dropPressed && player.form.canCarryItems, let held = player.carrying {
            // Special drop/place check before simple floor drop
            if !tryUseItem(held, allowPlaceInteractions: true) {
                dropItem(held, at: player.pos)
                player.carrying = nil
            }
            return
        }

        guard input.usePressed else { return }
        guard player.form.canCarryItems else {
            // Monkey can release Hanging Weight in Hamster Jam when grabbing near top pulley
            if currentLevelDef.number == 10,
               let wIdx = props.firstIndex(where: { $0.kind == .hangingWeight && $0.state == 0 }),
               abs(player.pos.x - props[wIdx].pos.x) < 60 && abs(player.pos.y - 260) < 90 {
                props[wIdx].state = 1
                events.append(.gateOpen(props[wIdx].pos))
                return
            }
            events.append(.emptyFail)
            setStatus("SHIFT TO WIZARD FORM (1) TO USE OBJECTS!", duration: 1.8)
            return
        }

        if let held = player.carrying {
            if !tryUseItem(held, allowPlaceInteractions: true) {
                // If standing right on top of another pickup, swap cleanly!
                if let nearby = nearbyPickupIndex() {
                    let oldHeld = held
                    player.carrying = items[nearby].kind
                    items[nearby].collected = true
                    items[nearby].visible = false
                    dropItem(oldHeld, at: player.pos)
                    events.append(.pickup(player.carrying!))
                    setStatus("PICKED UP \(player.carrying!.label)", duration: 1.8)
                }
            }
        } else if let idx = nearbyPickupIndex() {
            player.carrying = items[idx].kind
            items[idx].collected = true
            items[idx].visible = false
            events.append(.pickup(player.carrying!))
            setStatus("CARRYING \(player.carrying!.label)", duration: 1.8)
        } else {
            // Empty-handed interact with nearby kickable barrel / weight / bell / clock!
            tryEmptyHandInteract()
        }
    }

    private func nearbyPickupIndex() -> Int? {
        let pBox = player.rect
        return items.firstIndex { item in
            guard item.visible && !item.collected else { return false }
            let iRect = Rect(x: item.pos.x - 24, y: item.pos.y - 34, width: 48, height: 38)
            return pBox.intersects(iRect)
        }
    }

    private func tryEmptyHandInteract() {
        for idx in props.indices {
            let d = hypot(player.pos.x - props[idx].pos.x, player.pos.y - props[idx].pos.y)
            guard d < 64 else { continue }
            switch props[idx].kind {
            case .tntBarrel where props[idx].state == 0:
                props[idx].state = 1
                if let pIdx = props.firstIndex(where: { $0.id == props[idx].linkedId }) {
                    props[pIdx].state = 1
                }
                events.append(.magnetClank(props[idx].pos))
                setStatus("KEG OVERTURNED — BLACK POWDER SPILLED!", duration: 2.2)
                return

            case .hangingWeight where props[idx].state == 0:
                props[idx].state = 1
                events.append(.gateOpen(props[idx].pos))
                return

            case .clockMechanism:
                clockFreezeTimer = 9.0
                events.append(.bellToll(props[idx].pos))
                setStatus("CHRONOMETER MECHANISM PAUSED!", duration: 2.2)
                return

            default:
                break
            }
        }
    }

    @discardableResult
    private func tryUseItem(_ held: ItemKind, allowPlaceInteractions: Bool) -> Bool {
        player.castTimer = 0.25
        let dir = Double(player.facing.rawValue)

        switch held {
        case .bowAndArrow:
            projectiles.append(Projectile(kind: .arrow, pos: Vec2(player.pos.x + dir * 16, player.pos.y - 26), vel: Vec2(dir * 390, 0)))
            events.append(.shootArrow(player.pos))
            return true

        case .revolver:
            projectiles.append(Projectile(kind: .bullet, pos: Vec2(player.pos.x + dir * 16, player.pos.y - 28), vel: Vec2(dir * 480, 0)))
            events.append(.shootPistol(player.pos))
            return true

        case .metalRing:
            // If near hook slot, throw crisp upward arc toward hook!
            let aimUp = (currentLevelDef.number == 8 && (
                (props.first(where: { $0.id == "L8_hook1" && $0.state == 0 }) != nil && abs(player.pos.x - 334) < 90) ||
                (props.first(where: { $0.id == "L8_hook2" && $0.state == 0 }) != nil && abs(player.pos.x - 492) < 90)
            ))
            let vy = aimUp ? -280.0 : -140.0
            let vx = aimUp ? ((player.pos.x < 420 ? 334 - player.pos.x : 492 - player.pos.x) * 2.2) : (dir * 260.0)
            projectiles.append(Projectile(kind: .ring, pos: Vec2(player.pos.x, player.pos.y - 28), vel: Vec2(vx, vy)))
            player.carrying = nil
            events.append(.magnetClank(player.pos))
            return true

        case .bottleEmpty:
            if let bIdx = nearestProp(.waterBucket, radius: 68) {
                player.carrying = .bottleWater
                events.append(.pourWater(props[bIdx].pos))
                setStatus("FLASK FILLED WITH FRESH WATER!", duration: 2.0)
                return true
            }
            if let pIdx = nearestProp(.poisonDrip, radius: 68) {
                player.carrying = .bottlePoison
                events.append(.pourWater(props[pIdx].pos))
                setStatus("FLASK FILLED WITH VENOMOUS ACID!", duration: 2.0)
                return true
            }

        case .bottleWater:
            if let vIdx = nearestProp(.vinePlant, radius: 68) {
                props[vIdx].state += 1
                events.append(.growth(props[vIdx].pos))
                if props[vIdx].state >= 2 {
                    if let rIdx = ropes.firstIndex(where: { $0.id == props[vIdx].linkedId }) {
                        ropes[rIdx].visible = true
                    }
                    player.carrying = .bottleEmpty
                    setStatus("THE GIANT VINE GREW TO THE UPPER GALLERY!", duration: 2.4)
                } else {
                    setStatus("THE VINE SPROUTS — WATER IT ONCE MORE!", duration: 2.0)
                }
                return true
            }
            if let pIdx = nearestProp(.poisonDrip, radius: 68) {
                player.carrying = .bottlePoison
                events.append(.pourWater(props[pIdx].pos))
                setStatus("FLASK REFILLED WITH POISON DRIP!", duration: 2.0)
                return true
            }

        case .bottlePoison:
            if let bowlIdx = nearestProp(.dogBowl, radius: 74) {
                props[bowlIdx].state = 1
                if let dogIdx = props.firstIndex(where: { $0.id == props[bowlIdx].linkedId }) {
                    props[dogIdx].state = 3 // Dog knocked out / cleared!
                    openLinkedDoor(props[dogIdx].linkedId)
                }
                player.carrying = .bottleEmpty
                events.append(.pourWater(props[bowlIdx].pos))
                setStatus("HOUND PACIFIED — CHAMBER DOOR UNLOCKED!", duration: 2.5)
                return true
            }

        case .whip:
            events.append(.whipCrack(player.pos))
            if let dIdx = nearestProp(.dogWhippet, radius: 88) {
                props[dIdx].state += 1
                props[dIdx].pos.x += 28.0
                events.append(.dogBark(props[dIdx].pos))
                if props[dIdx].state >= 3 {
                    setStatus("WHIPPET DRIVEN TO THE WALL — BRIDGE CLEAR!", duration: 2.2)
                } else {
                    setStatus("WHIPPET RECOILS!", duration: 1.2)
                }
            }
            return true

        case .frog:
            if let sIdx = nearestProp(.signSpeak, radius: 72) {
                props[sIdx].state = 1
                openLinkedDoor(props[sIdx].linkedId)
                player.carrying = nil
                events.append(.frogCroak(props[sIdx].pos))
                setStatus("THE TOAD CROAKS ALOUD — IRON PORTCULLIS RISES!", duration: 2.6)
                return true
            }

        case .saxophone:
            events.append(.saxPlay(player.pos))
            if let bIdx = nearestProp(.babyObstacle, radius: 84), props[bIdx].state == 0 {
                props[bIdx].state = 1
                openLinkedDoor(props[bIdx].linkedId)
                setStatus("SOOTHING MELODY — GUARDIAN STEPS ASIDE!", duration: 2.4)
            }
            return true

        case .bowlEmpty:
            if let pIdx = nearestProp(.powderPile, radius: 70), props[pIdx].state >= 1 {
                player.carrying = .bowlPowder
                events.append(.pickup(.bowlPowder))
                setStatus("IRON BOWL FILLED WITH BLACK POWDER!", duration: 2.0)
                return true
            }

        case .bowlPowder:
            if let fIdx = nearestProp(.fuseSocket, radius: 72) {
                props[fIdx].state = 1 // Armed with powder!
                player.carrying = nil
                events.append(.drop(.bowlPowder))
                setStatus("POWDER BOWL SET ABOVE THE TRAPDOOR — LIGHT A TAPER!", duration: 2.4)
                return true
            }

        case .taperUnlit:
            if let bIdx = nearestProp(.brazier, radius: 72) {
                player.carrying = .taperLit
                events.append(.growth(props[bIdx].pos))
                setStatus("TAPER LIT AT THE BRAZIER!", duration: 2.0)
                return true
            }

        case .taperLit:
            if let fIdx = nearestProp(.fuseSocket, radius: 78) {
                if currentLevelDef.number == 5 && props[fIdx].state == 1 {
                    props[fIdx].state = 2
                    openLinkedDoor(props[fIdx].linkedId)
                    screenShake = 0.9
                    events.append(.explosion(props[fIdx].pos))
                    setStatus("KABOOM! VAULT FLOOR BREACHED!", duration: 2.6)
                    return true
                }
                if currentLevelDef.number == 15 && props[fIdx].state == 1 {
                    projectiles.append(Projectile(kind: .firework, pos: Vec2(props[fIdx].pos.x, props[fIdx].pos.y - 16), vel: Vec2(0, -340)))
                    events.append(.fireworkLaunch(props[fIdx].pos))
                    return true
                }
            }

        case .firework:
            if let fIdx = nearestProp(.fuseSocket, radius: 72) {
                props[fIdx].state = 1 // Armed below ceiling lock
                player.carrying = nil
                events.append(.drop(.firework))
                setStatus("FIREWORK PLANTED — IGNITE WITH THE LIT TAPER!", duration: 2.4)
                return true
            }

        case .bellHammer:
            if let bIdx = nearestProp(.bellMounted, radius: 78), props[bIdx].state >= 1 {
                props[bIdx].state = 2
                if let dIdx = props.firstIndex(where: { $0.id == props[bIdx].linkedId }) {
                    props[dIdx].state = 3
                    openLinkedDoor(props[dIdx].linkedId)
                }
                events.append(.bellToll(props[bIdx].pos))
                setStatus("BELL RANG! PAVLOV'S HOUND DROOLS & WANDERS OFF!", duration: 2.6)
                return true
            }

        case .tulipBulb:
            if let pIdx = nearestProp(.tulipPlot, radius: 74) {
                if props[pIdx].state >= 1 {
                    props[pIdx].state = 2
                    if let rIdx = ropes.firstIndex(where: { $0.id == props[pIdx].linkedId }) {
                        ropes[rIdx].visible = true
                    }
                    player.carrying = nil
                    events.append(.growth(props[pIdx].pos))
                    setStatus("COLOSSAL TULIP STALK SURGES UPWARD!", duration: 2.6)
                    return true
                } else {
                    setStatus("THE SOIL IS BARREN — FERTILIZE THE BED FIRST!", duration: 2.0)
                    return true
                }
            }

        case .banana:
            if let bIdx = nearestProp(.baboonKeeper, radius: 130) {
                props[bIdx].state = 1
                openLinkedDoor(props[bIdx].linkedId)
                events.append(.gateOpen(props[bIdx].pos))
                setStatus("THE BABOON YANKS THE PULLEY REACHING FOR THE BANANA!", duration: 2.6)
                return true
            }

        case .cannonball:
            if currentLevelDef.number == 12,
               let pIdx = platforms.firstIndex(where: { $0.id == "L12_crack" && $0.solid }),
               abs(player.pos.x - platforms[pIdx].rect.midX) < 62 && abs(player.pos.y - platforms[pIdx].rect.minY) < 40 {
                platforms[pIdx].solid = false
                player.carrying = nil
                screenShake = 0.75
                events.append(.explosion(Vec2(platforms[pIdx].rect.midX, platforms[pIdx].rect.midY)))
                setStatus("CANNONBALL SHATTERED THE VAULT ROOF!", duration: 2.5)
                return true
            }
            if let sIdx = nearestProp(.seesawCatapult, radius: 95) {
                props[sIdx].state = 1
                player.carrying = nil
                events.append(.magnetClank(props[sIdx].pos))
                setStatus("CANNONBALL PRIMED ON THE CATAPULT!", duration: 2.2)
                return true
            }

        case .axe:
            if let dIdx = platforms.firstIndex(where: { $0.style == .doorWood && $0.solid }),
               abs(player.pos.x - platforms[dIdx].rect.midX) < 62 && abs(player.pos.y - platforms[dIdx].rect.maxY) < 90 {
                platforms[dIdx].solid = false
                events.append(.axeChop(Vec2(platforms[dIdx].rect.midX, platforms[dIdx].rect.midY)))
                setStatus("OAK DOOR HEWN APART!", duration: 2.4)
                return true
            }

        case .pocketWatch:
            clockFreezeTimer = 10.0
            events.append(.bellToll(player.pos))
            setStatus("CHRONOMETER ACTIVATED — CLOCKWORK GATES FROZEN OPEN (10s)!", duration: 2.6)
            return true

        default:
            break
        }
        return false
    }

    private func nearestProp(_ kind: PropKind, radius: Double) -> Int? {
        var best: Int?
        var bestD = radius
        for idx in props.indices where props[idx].kind == kind {
            let d = hypot(player.pos.x - props[idx].pos.x, (player.pos.y - 16) - (props[idx].pos.y - props[idx].size.y * 0.4))
            if d < bestD {
                bestD = d
                best = idx
            }
        }
        return best
    }

    private func checkSpellAndTeleport() {
        let pBox = player.rect
        if !spellCollected {
            let spRect = Rect(x: currentLevelDef.spellPos.x - 18, y: currentLevelDef.spellPos.y - 26, width: 36, height: 36)
            if pBox.intersects(spRect) {
                spellCollected = true
                events.append(.spellCollect(currentLevelDef.spellPos))
                setStatus("SPELL FRAGMENT RECLAIMED — ENTER THE PORTAL ARCH!", duration: 2.8)
            }
        }
        if spellCollected {
            let tpRect = Rect(x: currentLevelDef.teleportPos.x - 20, y: currentLevelDef.teleportPos.y - 46, width: 40, height: 48)
            if pBox.intersects(tpRect) {
                events.append(.teleportComplete(currentLevelDef.teleportPos))
                phase = .levelComplete(timer: 1.6)
                setStatus("CHAMBER \(currentLevelDef.number) CLEARED!", duration: 1.6)
            }
        }
    }
}

private extension GameEvent {
    static func popOrHit(_ pos: Vec2) -> GameEvent { .balloonPop(pos) }
}
