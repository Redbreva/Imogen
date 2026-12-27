import AppleShims
import BBCFrame
import ImogenCore

/// What the page and the tests ask of this game (see BBCGameKit/Web/Sources/Game/WebMain.swift).
extension WebGame {
    /// True while a password is being typed, when the number keys are part of it and not function keys.
    var isTyping: Bool { scene.activePage == .chambers }

    /// True while keys play the game, and not a page or the title.
    var isPlaying: Bool {
        guard scene.activePage == .none, !scene.isPaused, case .playing = scene.engine.phase else { return false }
        return true
    }

    /// 1 to 4 change Imogen's form.
    var numberKeysInPlay: Int { isPlaying ? 4 : 0 }

    /// The duck flies, and pages turn, for as long as a key is held.
    func keyRepeated(_ code: UInt16) {
        typealias K = InputManager.K
        guard [K.space, K.enter, K.ret, K.deleteKey, K.left, K.right, K.up, K.down].contains(code) else { return }
        input.keyDown(code, characters: nil, isPlaying: isPlaying, isRepeat: true)
    }

    /// Command or Ctrl with S and L save and load a checkpoint, as in the Mac's Game menu.
    func command(_ letter: Character) -> Bool {
        switch letter {
        case "s": scene.triggerSaveIcon()
        case "l": scene.triggerLoadCheckpoint()
        default: return false
        }
        return true
    }

    /// This game's name for it.
    func toggleFullScreen() { toggleFullscreen() }

    /// 0 which form (0 wizard, 1 cat, 2 monkey, 3 duck), 1 changes left, 2 chamber, 3 things in the room, 8 how high Imogen is.
    func testState(_ which: Int32) -> Double {
        let e = scene.engine
        switch which {
        case 0: return Double(ImogenForm.allCases.firstIndex(of: e.player.form)!)
        case 1: return Double(e.changesRemaining)
        case 2: return Double(e.currentLevelDef.number)
        case 3: return Double(e.items.count + e.props.count + e.projectiles.count)
        case 4:
            switch e.phase {
            case .title: return 0
            case .victory: return 3
            default: return 1
            }
        case 6: return scene.isPaused ? 1 : 0
        case 8: return ImogenConfig.worldHeight - e.player.pos.y
        default: return e.player.pos.x
        }
    }

    /// 0 goes to a chamber, 1 changes form, 2 shows the hint, 3 clears the sparks and dust, 4 opens (1) or closes the morph wheel.
    func testSet(_ which: Int32, _ value: Int) {
        switch which {
        case 0: scene.engine.jumpToLevel(max(1, value), playingImmediately: true)
        case 1: scene.debugPump(seconds: 0.05, input: InputState(morphTo: ImogenForm.allCases[value % 4]))
        case 2: scene.debugShowHint()
        case 3: scene.debugClearEffects()
        default:
            scene.debugControllerFamily = value == 1 ? .playstation : nil
            scene.debugMorphWheelSelection = value == 1 ? .monkey : nil
        }
    }
}

/// The numbers for this game's backdrop, which its lighting uses too.
typealias TerrainUniforms = DungeonUniforms

extension FrameData {
    var terrain: TerrainUniforms? { dungeon }
    var playField: SIMD4<Float> {
        let r = arenaNormRect
        return SIMD4(r.x, r.y, r.x + r.z, r.y + r.w)
    }
}

extension InputManager {
    func keyDown(_ code: UInt16, characters: String?) { keyDown(code, characters: characters, isPlaying: game.isPlaying) }
}
