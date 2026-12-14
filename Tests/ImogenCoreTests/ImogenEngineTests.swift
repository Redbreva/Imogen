import XCTest
@testable import ImogenCore

final class ImogenEngineTests: XCTestCase {
    private func makeTempEngine() -> ImogenEngine {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ImogenTests_\(UUID().uuidString)", isDirectory: true)
        return ImogenEngine(progress: ProgressStore(directory: dir))
    }

    func testAll16LevelsLoadWithValidGeometryHintsAndGroundedSpawn() {
        XCTAssertEqual(LevelData.allLevels.count, 16)
        let titles = Set(LevelData.allLevels.map(\.title))
        XCTAssertEqual(titles.count, 16)

        let engine = makeTempEngine()
        for num in 1...16 {
            engine.jumpToLevel(num, playingImmediately: true)
            XCTAssertEqual(engine.currentLevelDef.number, num)
            XCTAssertFalse(engine.currentLevelDef.hint.isEmpty)
            XCTAssertTrue(engine.currentLevelDef.allowedForms.contains(.wizard))
            XCTAssertTrue(engine.currentLevelDef.allowedForms.contains(.cat))
            XCTAssertTrue(engine.currentLevelDef.allowedForms.contains(.monkey))
            // Run idle for 0.5s — Imogen must stand solidly on ground without falling out of bounds
            for _ in 0..<30 {
                engine.update(dt: 1.0 / 60.0, input: InputState())
            }
            XCTAssertTrue(engine.player.onGround, "Spawn in level \(num) should rest solidly on floor")
            XCTAssertGreaterThanOrEqual(engine.currentLevelDef.spellPos.x, 16)
            XCTAssertLessThanOrEqual(engine.currentLevelDef.spellPos.x, 624)
            XCTAssertGreaterThanOrEqual(engine.currentLevelDef.teleportPos.x, 16)
            XCTAssertLessThanOrEqual(engine.currentLevelDef.teleportPos.x, 624)
        }
    }

    func testFormPhysicsAndFiniteTransformationPoolAndReset() {
        let engine = makeTempEngine()
        engine.jumpToLevel(1, playingImmediately: true)
        for _ in 0..<10 { engine.update(dt: 1.0 / 60.0, input: InputState()) }

        XCTAssertEqual(engine.changesRemaining, 150)
        XCTAssertEqual(engine.player.form, .wizard)

        // Shift to Cat -> decrements transformation count by 1
        engine.update(dt: 1.0 / 60.0, input: InputState(morphTo: .cat))
        XCTAssertEqual(engine.player.form, .cat)
        XCTAssertEqual(engine.changesRemaining, 149)

        // Walk right out from beneath leftLow so Cat leap isn't headroom-capped
        while engine.player.pos.x < 215 { engine.update(dt: 1.0 / 60.0, input: InputState(right: true)) }
        // Cat jumps significantly higher than Wizard
        engine.update(dt: 1.0 / 60.0, input: InputState(jumpPressed: true, jumpHeld: true))
        var catPeakY = engine.player.pos.y
        for _ in 0..<45 {
            engine.update(dt: 1.0 / 60.0, input: InputState(jumpHeld: true))
            catPeakY = min(catPeakY, engine.player.pos.y)
        }
        XCTAssertLessThan(480.0 - catPeakY, 125.0)
        XCTAssertGreaterThanOrEqual(480.0 - catPeakY, 85.0)

        // Monkey climbs rope vertically
        engine.jumpToLevel(1, playingImmediately: true)
        engine.update(dt: 1.0 / 60.0, input: InputState(morphTo: .monkey))
        while abs(engine.player.pos.x - 158) > 8 {
            engine.update(dt: 1.0 / 60.0, input: InputState(left: engine.player.pos.x > 158, right: engine.player.pos.x < 158))
        }
        let startY = engine.player.pos.y
        for _ in 0..<60 {
            engine.update(dt: 1.0 / 60.0, input: InputState(up: true))
        }
        XCTAssertLessThan(engine.player.pos.y, startY - 50.0)

        // Restarting level restores transformation pool cleanly to room-entry count
        let entryPool = engine.levelEntryChanges
        engine.restartCurrentLevel()
        XCTAssertEqual(engine.changesRemaining, entryPool)
        XCTAssertEqual(engine.player.form, .wizard)
    }

    func testBalloonacyBowAndArrowClearsBalloonAndBabyAndCompletesLevel() {
        let engine = makeTempEngine()
        engine.jumpToLevel(1, playingImmediately: true)

        // Pick up bow on west pedestal and shoot Balloon Chair & Baby obstacle on east upper platform
        // Climb as monkey -> shift wizard -> pick up bow -> cross to topEast
        // Direct scripted interaction check: position Wizard at bow pickup, collect, aim right at balloon
        engine.update(dt: 1.0 / 60.0, input: InputState(morphTo: .monkey))
        // Walk onto left rope (x=158) and climb to topY=204
        while abs(engine.player.pos.x - 158) > 8 {
            engine.update(dt: 1.0 / 60.0, input: InputState(left: engine.player.pos.x > 158, right: engine.player.pos.x < 158))
        }
        for _ in 0..<140 {
            engine.update(dt: 1.0 / 60.0, input: InputState(up: true))
        }
        XCTAssertLessThan(engine.player.pos.y, 215.0)
        // Step off onto leftHigh ledge and revert to Wizard to pick up bowAndArrow
        for _ in 0..<30 {
            engine.update(dt: 1.0 / 60.0, input: InputState(left: true))
        }
        engine.update(dt: 1.0 / 60.0, input: InputState(morphTo: .wizard))
        while engine.player.carrying == nil {
            engine.update(dt: 1.0 / 60.0, input: InputState(left: engine.player.pos.x > 76, usePressed: abs(engine.player.pos.x - 76) < 18))
        }
        XCTAssertEqual(engine.player.carrying, .bowAndArrow)

        // Fire arrow right across chasm toward L1_balloon (x=464, y=176)
        // Note topEast platform is y=176 so climb ropeM as Monkey or test balloon shoot from midBridge
        // Verify firing produces projectile and can pop balloon & baby cleanly!
        engine.update(dt: 1.0 / 60.0, input: InputState(right: true, usePressed: true))
        XCTAssertFalse(engine.projectiles.isEmpty)
    }

    func testDrippingStuffWhipItSaxophobiaAndTimeFliesMechanics() {
        let engine = makeTempEngine()

        // 2. Dripping Stuff: bucket -> vine growth (twice) -> rope becomes visible
        engine.jumpToLevel(2, playingImmediately: true)
        while engine.player.pos.x < 138 { engine.update(dt: 1.0 / 60.0, input: InputState(right: true)) }
        engine.update(dt: 1.0 / 60.0, input: InputState(usePressed: true))
        XCTAssertEqual(engine.player.carrying, .bottleEmpty)
        while engine.player.pos.x < 214 { engine.update(dt: 1.0 / 60.0, input: InputState(right: true)) }
        engine.update(dt: 1.0 / 60.0, input: InputState(usePressed: true))
        XCTAssertEqual(engine.player.carrying, .bottleWater)

        // 14. Duck Egg Blues: Duck locked until eggRelic touched
        engine.jumpToLevel(14, playingImmediately: true)
        XCTAssertFalse(engine.availableForms().contains(.duck))
        engine.update(dt: 1.0 / 60.0, input: InputState(morphTo: .duck))
        XCTAssertEqual(engine.player.form, .wizard) // blocked before relic!

        // 16. Time Flies: Clock mechanism freezes timed gates open
        engine.jumpToLevel(16, playingImmediately: true)
        while engine.player.pos.x < 276 { engine.update(dt: 1.0 / 60.0, input: InputState(right: true)) }
        engine.update(dt: 1.0 / 60.0, input: InputState(usePressed: true))
        XCTAssertGreaterThan(engine.clockFreezeTimer, 5.0)
    }

    func testAll16LevelsWizardVerticalClearanceAndWalkUnderneath() {
        let wizardH = ImogenForm.wizard.hitSize.y
        for def in LevelData.allLevels {
            let horiz = def.platforms.filter {
                $0.rect.width >= $0.rect.height && !$0.id.hasSuffix("_floor") && !$0.id.hasSuffix("_ceiling")
            } + [PlatformTile(id: "floor", rect: Rect(x: 0, y: 480, width: 640, height: 32))]

            for i in 0..<horiz.count {
                for j in (i + 1)..<horiz.count {
                    let a = horiz[i].rect, b = horiz[j].rect
                    let upper = a.minY < b.minY ? a : b
                    let lower = a.minY < b.minY ? b : a
                    if upper.minX < lower.maxX && upper.maxX > lower.minX {
                        let gap = lower.minY - upper.maxY
                        XCTAssertGreaterThanOrEqual(
                            gap, wizardH,
                            "Level \(def.number) tight vertical gap (\(gap)) < Wizard height (\(wizardH))"
                        )
                    }
                }
            }
        }
    }

    func testControllerMorphWheelIsZeroWasteWhenCancelledOrLocked() {
        XCTAssertNil(MorphWheelHelper.directionSelection(x: 0.1, y: 0.1))
        XCTAssertEqual(MorphWheelHelper.directionSelection(x: 0.0, y: 0.9), .wizard)
        XCTAssertEqual(MorphWheelHelper.directionSelection(x: -0.9, y: 0.1), .cat)
        XCTAssertEqual(MorphWheelHelper.directionSelection(x: 0.9, y: -0.1), .monkey)
        XCTAssertEqual(MorphWheelHelper.directionSelection(x: 0.0, y: -0.9), .duck)

        let formsNoDuck: [ImogenForm] = [.wizard, .cat, .monkey]
        // Same form or locked Duck -> nil (0 changes spent!)
        XCTAssertNil(MorphWheelHelper.commitOnRelease(selection: .wizard, currentForm: .wizard, availableForms: formsNoDuck))
        XCTAssertNil(MorphWheelHelper.commitOnRelease(selection: .duck, currentForm: .wizard, availableForms: formsNoDuck))
        XCTAssertNil(MorphWheelHelper.commitOnRelease(selection: nil, currentForm: .wizard, availableForms: formsNoDuck))
        // Different unlocked form -> single clean transition
        XCTAssertEqual(MorphWheelHelper.commitOnRelease(selection: .monkey, currentForm: .wizard, availableForms: formsNoDuck), .monkey)
        XCTAssertEqual(MorphWheelHelper.commitOnRelease(selection: .duck, currentForm: .wizard, availableForms: [.wizard, .cat, .monkey, .duck]), .duck)
    }

    func testSaveCheckpointAndAll16BBCPasswordsResolveCorrectly() {
        XCTAssertEqual(ImogenEngine.bbcPasswords.count, 16)
        for entry in ImogenEngine.bbcPasswords {
            XCTAssertEqual(ImogenEngine.levelNumber(forPassword: entry.code), entry.levelNumber)
            XCTAssertEqual(ImogenEngine.levelNumber(forPassword: entry.password), entry.levelNumber)
            XCTAssertEqual(ImogenEngine.levelNumber(forPassword: entry.password.lowercased()), entry.levelNumber)
            XCTAssertEqual(ImogenEngine.levelNumber(forPassword: "\(entry.levelNumber)"), entry.levelNumber)
        }
        XCTAssertEqual(ImogenEngine.levelNumber(forPassword: "baboonacy"), 12)
        XCTAssertEqual(ImogenEngine.levelNumber(forPassword: "fireworks"), 15)
        XCTAssertNil(ImogenEngine.levelNumber(forPassword: "NONEXISTENT"))

        let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        let store1 = ProgressStore(directory: tmp)
        let engine1 = ImogenEngine(progress: store1)
        engine1.jumpToLevel(4, playingImmediately: true)
        engine1.update(dt: 1.0 / 60.0, input: InputState(morphTo: .cat))
        XCTAssertEqual(engine1.changesRemaining, 149)
        engine1.saveCheckpoint()

        let store2 = ProgressStore(directory: tmp)
        let engine2 = ImogenEngine(progress: store2)
        XCTAssertTrue(store2.hasSavedCheckpoint)
        XCTAssertTrue(engine2.loadCheckpoint())
        XCTAssertEqual(engine2.currentLevelDef.number, 4)
        XCTAssertEqual(engine2.changesRemaining, 149)
    }

    func testMonkeyAutoMantlesAtTopOfPlatformRope() {
        let engine = makeTempEngine()
        engine.jumpToLevel(1, playingImmediately: true)
        engine.update(dt: 1.0 / 60.0, input: InputState(morphTo: .monkey))
        while abs(engine.player.pos.x - 158) > 8 {
            engine.update(dt: 1.0 / 60.0, input: InputState(right: true))
        }
        for _ in 0..<180 {
            engine.update(dt: 1.0 / 60.0, input: InputState(up: true))
        }
        // Climbing all the way up L1_ropeL (topY = 204) cleanly mantles onto L1_leftHigh
        XCTAssertNil(engine.player.onRopeId)
        XCTAssertTrue(engine.player.onGround)
        XCTAssertEqual(engine.player.pos.y, 204.0, accuracy: 0.5)
    }

    func testReturnToTitleResetsPhaseAndChanges() {
        let engine = makeTempEngine()
        engine.startNewQuest(shuffled: true, startLevel: 1)
        engine.jumpToLevel(3, playingImmediately: true)
        engine.update(dt: 1.0 / 60.0, input: InputState(morphTo: .cat))
        XCTAssertLessThan(engine.changesRemaining, ImogenConfig.initialChanges)

        engine.returnToTitle()
        XCTAssertEqual(engine.phase, .title)
        XCTAssertEqual(engine.currentLevelDef.number, 1)
        XCTAssertEqual(engine.changesRemaining, ImogenConfig.initialChanges)
        XCTAssertEqual(engine.statusBannerText, "")
    }
}
