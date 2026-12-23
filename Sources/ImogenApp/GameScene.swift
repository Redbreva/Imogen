import AppKit
import BBCController
import BBCFrame
import CoreGraphics
import ImogenCore
import simd

protocol GameSceneHost: AnyObject {
    func toggleFullScreen()
    func quitApp()
}

final class GameScene {
    /// Overlay pages shown over a solid background inside the picture.
    enum Page { case none, manual, controls, chambers }

    let engine = ImogenEngine()
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    weak var host: GameSceneHost?

    var displayMode: RenderDisplayMode = .modern {
        didSet { audio.bbcMicroAudio = (displayMode == .micro) }
    }
    var muted: Bool = false { didSet { audio.masterMuted = muted } }
    var showHint: Bool = false
    var debugMorphWheelSelection: ImogenForm?
    var debugControllerFamily: InputManager.ControllerFamily?

    /// The function-key strip's place in the host view (points, y up), the view's size, and the key under the mouse.
    var stripRect: CGRect = .zero
    var hostViewSize: CGSize = .zero
    var stripHover: Int?

    private enum BBCIconAction {
        case saveDisc, toggleMusic, chambers
        case morph(ImogenForm)
    }

    private var atlas: Atlas { renderer.atlas }
    private var effects = Effects()
    private(set) var isPaused: Bool = false
    private(set) var activePage: Page = .none
    private var instructionsPage: Int = 0
    private var instrPrevRect: CGRect = .zero
    private var instrNextRect: CGRect = .zero
    private var instrCloseRect: CGRect = .zero
    private var instrPanelRect: CGRect = .zero
    private var bbcIconPointerIndex: Int? = nil
    private var bbcIconRects: [(action: BBCIconAction, rect: CGRect)] = []
    private var pendingIconMorph: ImogenForm? = nil
    private var passwordText: String = ""
    private var passwordError: String = ""
    private var passwordListIndex: Int = 0
    private var passwordRowRects: [CGRect] = []
    private var passwordConfirmRect: CGRect = .zero
    private var passwordCancelRect: CGRect = .zero
    private var catStillTimer: Double = 0
    private var wizardLastFacing: Facing = .right
    private var wizardTurnTimer: Double = 0
    private var duckWingPhase: Double = 0
    private var startShuffled: Bool = false
    private var musicOn: Bool = true

    /// F8: keyboard only (the default), or a joystick / game controller as well; kept between runs.
    let controllerSession: BBCControllerSession
    private var controlMode: ControlMode { controllerSession.mode }

    private var time: Double = 0
    private var fade: Float = 1
    private var accumulator: Double = 0
    private let fixedStep = 1.0 / 60.0
    private var viewPoints = CGSize(width: 1024, height: 768)
    private var pixelHeight: Float = 1536

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.audio = audio
        self.input = input
        self.controllerSession = BBCControllerSession(monitor: input.controllerMonitor, allowedModes: [.keys, .joystick])
        input.setDevices(controller: controllerSession.isJoystickActive)
    }

    // World coordinate converter: ImogenCore is Y-down (0 top .. 512 bottom), Metal world is Y-up (512 top .. 0 bottom)
    private func w(_ x: Double, _ y: Double) -> SIMD2<Float> {
        SIMD2(Float(x), Float(ImogenConfig.worldHeight - y))
    }

    private func w(_ v: Vec2) -> SIMD2<Float> { w(v.x, v.y) }

    private var isTitle: Bool {
        if case .title = engine.phase { return true }
        return false
    }

    private var isVictory: Bool {
        if case .victory = engine.phase { return true }
        return false
    }

    private var isPlayingPhase: Bool {
        if case .playing = engine.phase { return true }
        if case .levelIntro = engine.phase { return true }
        if case .levelComplete = engine.phase { return true }
        return false
    }

    private var isMicro: Bool { displayMode == .micro }

    /// Exact aspect-preserving 5:4 (640x512) playfield centered inside the 4:3 picture between top and bottom bands.
    private var arenaRect: CGRect {
        let W = max(1, Float(viewPoints.width)), H = max(1, Float(viewPoints.height))
        let s = H / 768
        let aspect = Float(ImogenConfig.worldWidth / ImogenConfig.worldHeight)
        let topBand: Float = isMicro ? 96 * s : 48 * s
        let bottomBand: Float = isMicro ? 28 * s : 44 * s
        let availH = max(64, H - topBand - bottomBand)
        let aw = max(64, min(W, availH * aspect))
        let ah = aw / aspect
        return CGRect(x: CGFloat((W - aw) * 0.5), y: CGFloat(bottomBand),
                      width: CGFloat(aw), height: CGFloat(ah))
    }

    // MARK: - Function keys

    /// The twelve keys on the strip, as they stand now.
    func stripKeys() -> [StripKey] {
        let playing = isPlayingPhase && !isPaused
        let inGame = !isTitle && !isVictory
        let f8Active = (isTitle || isPaused) && controllerSession.canToggleF8
        let f8State: StripKey.State = f8Active ? (controllerSession.f8IsHighlighted ? .on : .normal) : .dim
        let isHintVisible = showHint && engine.statusBannerTimer > 0 && engine.statusBannerText.hasPrefix("[")
        return [
            StripKey(label: "F1", title: isTitle ? "PLAY" : (isPaused ? "RESUME" : "PLAYING"),
                     state: isTitle || isPaused ? .normal : (isVictory ? .dim : .on)),
            StripKey(label: "F2", title: "PAUSE", status: isPaused ? "ON" : "",
                     state: isPlayingPhase ? (isPaused ? .on : .normal) : .dim),
            StripKey(label: "F3", title: "SOUND", status: muted ? "OFF" : "ON"),
            StripKey(label: "F4", title: "MUSIC", status: musicOn ? "ON" : "OFF"),
            StripKey(label: "F5", title: "MANUAL",
                     state: isVictory ? .dim : (activePage == .manual ? .on : .normal)),
            StripKey(label: "F6", title: "CONTROLS",
                     state: (isTitle || isPaused) ? (activePage == .controls ? .on : .normal) : .dim),
            StripKey(label: "F7", title: "CHAMBERS",
                     state: activePage == .chambers ? .on : .normal),
            StripKey(label: "F8", title: "CONTROL", status: controllerSession.mode.title, state: f8State),
            isTitle
                ? StripKey(label: "F9", title: "QUEST", status: startShuffled ? "SHUFFLE" : "CLASSIC")
                : StripKey(label: "F9", title: "HINT", status: isHintVisible ? "ON" : "",
                           state: playing ? (isHintVisible ? .on : .normal) : .dim),
            StripKey(label: "F10", title: "FULLSCRN"),
            StripKey.endGame(isActiveGame: inGame, state: isTitle ? .dim : .normal),
            StripKey(label: "F12", title: "HI-RES", status: isMicro ? "OFF" : "ON",
                     state: isMicro ? .normal : .on),
        ]
    }

    /// A function key pressed, or its button on the strip clicked (1-12).
    func pressKey(_ f: Int) {
        let keys = stripKeys()
        guard (1 ... 12).contains(f), keys[f - 1].state != .dim else { return }
        switch f {
        case 1:
            if isTitle {
                audio.menuSelect()
                startGame()
            } else if isPaused {
                controllerSession.clearPauseBanner()
                activePage = .none
                isPaused = false
                input.clearGameplayEdges()
            }
        case 2:
            if isPaused {
                controllerSession.clearPauseBanner()
                activePage = .none
                isPaused = false
                input.clearGameplayEdges()
            } else {
                pauseIfPlaying()
            }
        case 3:
            toggleMute()
        case 4:
            toggleMusic()
        case 5:
            if activePage == .manual { closeInstructions() } else { openInstructions(page: 0) }
            audio.menuMove()
        case 6:
            activePage = activePage == .controls ? .none : .controls
            audio.menuMove()
        case 7:
            if activePage == .chambers { closeChambersPage() } else { openChambersPage() }
            audio.menuMove()
        case 8:
            controllerSession.cycleMode()
            input.setDevices(controller: controllerSession.isJoystickActive)
            audio.menuMove()
        case 9:
            if isTitle {
                startShuffled.toggle()
                audio.menuMove()
            } else {
                toggleHintBanner()
            }
        case 10:
            host?.toggleFullScreen()
        case 11:
            audio.menuSelect()
            returnToTitle()
        case 12:
            cycleDisplayMode()
        default:
            break
        }
    }

    // MARK: - Actions

    func startGame(shuffled: Bool? = nil) {
        controllerSession.clearPauseBanner()
        let shuf = shuffled ?? startShuffled
        effects.reset()
        isPaused = false
        activePage = .none
        bbcIconPointerIndex = nil
        pendingIconMorph = nil
        catStillTimer = 0
        wizardTurnTimer = 0
        wizardLastFacing = .right
        duckWingPhase = 0
        showHint = false
        input.clearAll()
        engine.startNewQuest(shuffled: shuf, startLevel: 1)
    }

    func selectLevel(_ number: Int) {
        effects.reset()
        isPaused = false
        activePage = .none
        bbcIconPointerIndex = nil
        pendingIconMorph = nil
        catStillTimer = 0
        wizardTurnTimer = 0
        wizardLastFacing = .right
        duckWingPhase = 0
        showHint = false
        input.clearAll()
        engine.jumpToLevel(number)
    }

    func openInstructions(page: Int = 0) {
        instructionsPage = max(0, min(InstructionsBook.pages.count - 1, page))
        activePage = .manual
        if isPlayingPhase { isPaused = true }
        input.clearGameplayEdges()
    }

    func closeInstructions() {
        if activePage == .manual { activePage = .none }
        input.clearGameplayEdges()
    }

    func triggerSaveIcon() {
        guard isPlayingPhase || isVictory else { return }
        audio.menuSelect()
        engine.saveCheckpoint()
    }

    func triggerLoadCheckpoint() {
        audio.menuSelect()
        if isTitle {
            engine.startNewQuest(shuffled: false, startLevel: 1)
        }
        isPaused = false
        activePage = .none
        bbcIconPointerIndex = nil
        engine.loadCheckpoint()
        input.clearGameplayEdges()
    }

    func openChambersPage() {
        passwordText = ""
        passwordError = ""
        passwordListIndex = max(0, ImogenEngine.bbcPasswords.firstIndex(where: { $0.levelNumber == engine.currentLevelDef.number }) ?? 0)
        activePage = .chambers
        bbcIconPointerIndex = nil
        _ = input.consumeTypedCharacters()
        input.clearGameplayEdges()
    }

    func closeChambersPage() {
        if activePage == .chambers { activePage = .none }
        input.clearGameplayEdges()
    }

    /// F12: Hi-Res or the BBC Micro picture.
    func cycleDisplayMode() {
        displayMode = displayMode == .modern ? .micro : .modern
        UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode")
    }

    /// The display to start in: Classic the first time the game is run, then the one last chosen.
    func restoreDisplayMode() {
        displayMode = (UserDefaults.standard.object(forKey: "displayMode") as? Int).flatMap(RenderDisplayMode.init(rawValue:)) ?? .micro
    }

    func toggleMute() { muted.toggle() }

    func toggleMusic() {
        musicOn.toggle()
        audio.setMusicEnabled(musicOn)
    }

    func togglePause() {
        guard isPlayingPhase else { return }
        isPaused.toggle()
        if isPaused {
            input.clearGameplayEdges()
        } else {
            controllerSession.clearPauseBanner()
        }
    }

    func pauseIfPlaying() {
        if isPlayingPhase && !isPaused {
            isPaused = true
            input.clearAll()
        }
    }

    func returnToTitle() {
        controllerSession.clearPauseBanner()
        isPaused = false
        activePage = .none
        bbcIconPointerIndex = nil
        pendingIconMorph = nil
        showHint = false
        effects.reset()
        input.clearAll()
        engine.returnToTitle()
    }

    // MARK: - Debug / Snapshot Helpers

    func debugSetView(_ points: CGSize, pixelHeight: CGFloat) {
        self.viewPoints = points
        self.pixelHeight = Float(pixelHeight)
    }

    func debugPump(seconds: Double, input ins: InputState = InputState()) {
        let steps = max(1, Int((seconds * 60).rounded()))
        for _ in 0..<steps {
            time += fixedStep
            engine.update(dt: fixedStep, input: ins)
            advanceDuckWingPhase(fixedStep)
            drainEvents()
            effects.update(dt: Float(fixedStep))
        }
    }

    private func advanceDuckWingPhase(_ dt: Double) {
        guard isPlayingPhase && !isPaused && activePage == .none &&
              engine.player.form == .duck else {
            duckWingPhase = 0
            return
        }
        let wingRate: Double
        if engine.player.flapTimer > 0 {
            wingRate = 15.0
        } else if !engine.player.onGround {
            wingRate = 8.5
        } else if abs(engine.player.vel.x) > 8 {
            wingRate = 7.5
        } else {
            wingRate = 4.5
        }
        duckWingPhase = (duckWingPhase + dt * wingRate).truncatingRemainder(dividingBy: 6.0)
    }

    func debugPause() { isPaused = true }
    func debugUnpause() { isPaused = false }
    func debugShowInstructions(page: Int = 0) {
        instructionsPage = max(0, min(InstructionsBook.pages.count - 1, page))
        activePage = .manual
    }
    func debugShowControls() { activePage = .controls }
    func debugShowChambers(text: String = "SAXOPHOBIA") {
        passwordText = text
        passwordError = ""
        passwordListIndex = max(0, ImogenEngine.bbcPasswords.firstIndex(where: { $0.password == text }) ?? 0)
        activePage = .chambers
    }
    func debugHideOverlays() {
        activePage = .none
    }
    func debugShowHint() {
        showHint = true
        engine.setHintStatus()
    }
    func debugSetCatStillTimer(_ t: Double) { catStillTimer = t }
    func debugClearEffects() { effects.reset() }

    private func toggleHintBanner() {
        let isHintVisible = showHint && engine.statusBannerTimer > 0 && engine.statusBannerText.hasPrefix("[")
        if isHintVisible {
            showHint = false
            engine.clearStatusBanner()
        } else {
            showHint = true
            engine.setHintStatus()
        }
        audio.menuMove()
    }

    private func wrapText(_ text: String, maxWidth: Float, size: Float, style: FontStyle, batch: SpriteBatch) -> [String] {
        let words = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return [] }
        var lines: [String] = []
        var current = ""
        for word in words {
            let candidate = current.isEmpty ? word : "\(current) \(word)"
            if current.isEmpty || batch.textWidth(candidate, size: size, style: style) <= maxWidth {
                current = candidate
            } else {
                lines.append(current)
                current = word
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines
    }

    // MARK: - Frame Update

    func update(dt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        let clamped = min(max(dt, 0), 0.05)
        time += clamped

        let isActivePlaying = (isPlayingPhase && !isPaused && activePage == .none)
        let ctrlTick = controllerSession.tick(
            dt: clamped,
            isPlaying: isActivePlaying,
            isPaused: isPaused,
            allowBatteryPopup: !isTitle && !isVictory
        )
        if ctrlTick.shouldAutoPause { pauseIfPlaying() }
        input.setDevices(controller: controllerSession.isJoystickActive)
        for (code, f) in KeyStrip.fKeyCodes where input.wasPressed(code) { pressKey(f) }

        if activePage != .chambers {
            if input.wasPressed(InputManager.K.m) { toggleMute() }
            if input.wasPressed(InputManager.K.g) { cycleDisplayMode() }
            if input.wasPressed(InputManager.K.f) { host?.toggleFullScreen() }
            if activePage == .none && isPlayingPhase && !isPaused {
                if input.wasPressed(InputManager.K.h) {
                    toggleHintBanner()
                }
                if input.wasPressed(InputManager.K.slash) { openChambersPage() }
            }
        }

        switch activePage {
        case .chambers:
            updateChambersPage(dt: clamped)
            input.clearGameplayEdges()
        case .manual:
            updateInstructions(dt: clamped)
            input.clearGameplayEdges()
        case .controls:
            updateControls(dt: clamped)
            input.clearGameplayEdges()
        case .none:
            if isTitle {
                updateTitle(dt: clamped)
                input.clearGameplayEdges()
            } else if isPaused {
                updatePaused(dt: clamped)
                input.clearGameplayEdges()
            } else if isVictory {
                updateVictory(dt: clamped)
                input.clearGameplayEdges()
            } else {
                updatePlaying(clamped)
            }
        }

        if isPlayingPhase && !isPaused && activePage == .none &&
            engine.player.form == .cat && engine.player.onGround && abs(engine.player.vel.x) <= 8 {
            catStillTimer += clamped
        } else {
            catStillTimer = 0
        }

        if isPlayingPhase && !isPaused && activePage == .none &&
            engine.player.form == .wizard {
            if engine.player.facing != wizardLastFacing {
                wizardLastFacing = engine.player.facing
                wizardTurnTimer = 0.095
            } else if wizardTurnTimer > 0 {
                wizardTurnTimer = max(0, wizardTurnTimer - clamped)
            }
        } else {
            wizardTurnTimer = 0
            wizardLastFacing = engine.player.facing
        }
        advanceDuckWingPhase(clamped)

        let sceneActs = input.consumeSceneActions()
        if sceneActs.cycleDisplay { cycleDisplayMode() }
        if sceneActs.toggleHint && isPlayingPhase {
            toggleHintBanner()
        }

        effects.update(dt: Float(clamped))
        input.updateLightBar(form: engine.player.form, spellCollected: engine.spellCollected)
        input.endFrame()
    }

    private func updateTitle(dt: Double) {
        if input.wasPressed(InputManager.K.i) {
            audio.menuSelect()
            openInstructions(page: 0)
            return
        }
        if input.wasPressed(InputManager.K.p) {
            audio.menuSelect()
            openInstructions(page: InstructionsBook.passwordsPageIndex)
            return
        }
        let m = input.menu(dt: dt)
        if m.confirm {
            audio.menuSelect()
            startGame()
        }
    }

    private func updatePaused(dt: Double) {
        if input.wasPressed(InputManager.K.r) {
            controllerSession.clearPauseBanner()
            isPaused = false
            activePage = .none
            engine.restartCurrentLevel()
            audio.menuSelect()
            return
        }
        let m = input.menu(dt: dt)
        // The drop-out screen offers Space for the keys
        if m.pause || m.back || input.consumeControllerPauseEdge() || (controllerSession.pauseBanner == .disconnected && m.confirm) {
            controllerSession.clearPauseBanner()
            isPaused = false
            input.clearGameplayEdges()
        }
    }

    private func updateControls(dt: Double) {
        let m = input.menu(dt: dt)
        if m.back || input.consumeControllerPauseEdge() {
            activePage = .none
            audio.menuMove()
            return
        }
        if isTitle && m.confirm {
            audio.menuSelect()
            startGame()
        }
    }

    private func updateInstructions(dt: Double) {
        let count = InstructionsBook.pages.count
        let m = input.menu(dt: dt)
        if m.back || input.consumeControllerPauseEdge() {
            audio.menuSelect()
            closeInstructions()
            return
        }
        if input.wasPressed(InputManager.K.p) {
            instructionsPage = InstructionsBook.passwordsPageIndex
            audio.menuMove()
            return
        }
        if m.left {
            instructionsPage = (instructionsPage + count - 1) % count
            audio.menuMove()
            return
        }
        if m.right {
            instructionsPage = (instructionsPage + 1) % count
            audio.menuMove()
            return
        }
        if let pt = input.consumeClick() {
            if instrCloseRect.contains(pt) || !instrPanelRect.contains(pt) {
                audio.menuSelect()
                closeInstructions()
            } else if instrPrevRect.contains(pt) {
                instructionsPage = (instructionsPage + count - 1) % count
                audio.menuMove()
            } else {
                instructionsPage = (instructionsPage + 1) % count
                audio.menuMove()
            }
            return
        }
        if m.confirm {
            instructionsPage = (instructionsPage + 1) % count
            audio.menuMove()
        }
    }

    private func updateVictory(dt: Double) {
        let m = input.menu(dt: dt)
        if m.confirm || m.back {
            audio.menuSelect()
            returnToTitle()
        }
    }

    private func activeBBCIconActions() -> [BBCIconAction] {
        var list: [BBCIconAction] = [
            .saveDisc,
            .toggleMusic,
            .chambers,
            .chambers,
            .morph(.wizard),
            .morph(.cat),
            .morph(.monkey)
        ]
        if engine.availableForms().contains(.duck) {
            list.append(.morph(.duck))
        }
        return list
    }

    private func performBBCIconAction(_ action: BBCIconAction) {
        switch action {
        case .saveDisc:
            triggerSaveIcon()
        case .toggleMusic:
            audio.menuSelect()
            toggleMute()
        case .chambers:
            audio.menuSelect()
            openChambersPage()
        case .morph(let form):
            pendingIconMorph = form
        }
    }

    private func submitPasswordEntry() {
        let trimmed = passwordText.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if trimmed == "QUIT" {
            audio.menuSelect()
            closeChambersPage()
            if isPlayingPhase { isPaused = true }
            return
        }
        if trimmed.isEmpty {
            let entry = ImogenEngine.bbcPasswords[passwordListIndex]
            audio.menuSelect()
            closeChambersPage()
            isPaused = false
            engine.jumpToLevel(entry.levelNumber, playingImmediately: true)
            engine.setStatusBanner("WARPED TO \(entry.code): \(entry.password)")
            return
        }
        if let target = ImogenEngine.levelNumber(forPassword: trimmed) {
            let entry = ImogenEngine.passwordEntry(forLevel: target)
            audio.menuSelect()
            closeChambersPage()
            isPaused = false
            engine.jumpToLevel(target, playingImmediately: true)
            engine.setStatusBanner("WARPED TO \(entry.code): \(entry.password)")
        } else {
            audio.menuMove()
            passwordError = "UNKNOWN PASSWORD '\(trimmed)' — PICK A CHAMBER OR TRY A..P"
        }
    }

    private func updateChambersPage(dt: Double) {
        let typed = input.consumeTypedCharacters()
        for ch in typed.uppercased() {
            if (ch >= "A" && ch <= "Z") || (ch >= "0" && ch <= "9") || ch == "-" || ch == " " {
                if passwordText.count < 18 {
                    passwordText.append(ch)
                    passwordError = ""
                }
            }
        }
        if input.wasPressed(InputManager.K.deleteKey) && !passwordText.isEmpty {
            passwordText.removeLast()
            passwordError = ""
        }
        if input.wasPressed(InputManager.K.esc) {
            audio.menuSelect()
            closeChambersPage()
            return
        }
        if input.wasPressed(InputManager.K.up) {
            let n = ImogenEngine.bbcPasswords.count
            passwordListIndex = (passwordListIndex + n - 1) % n
            passwordText = ImogenEngine.bbcPasswords[passwordListIndex].password
            passwordError = ""
            audio.menuMove()
            return
        }
        if input.wasPressed(InputManager.K.down) {
            let n = ImogenEngine.bbcPasswords.count
            passwordListIndex = (passwordListIndex + 1) % n
            passwordText = ImogenEngine.bbcPasswords[passwordListIndex].password
            passwordError = ""
            audio.menuMove()
            return
        }
        if input.wasPressed(InputManager.K.enter) || input.wasPressed(InputManager.K.ret) {
            submitPasswordEntry()
            return
        }
        if let pt = input.consumeClick() {
            if passwordCancelRect.contains(pt) {
                audio.menuSelect()
                closeChambersPage()
            } else if passwordConfirmRect.contains(pt) {
                submitPasswordEntry()
            } else if let idx = passwordRowRects.firstIndex(where: { $0.contains(pt) }) {
                let entry = ImogenEngine.bbcPasswords[idx]
                audio.menuSelect()
                closeChambersPage()
                isPaused = false
                engine.jumpToLevel(entry.levelNumber, playingImmediately: true)
                engine.setStatusBanner("WARPED TO \(entry.code): \(entry.password)")
            }
            return
        }
        let m = input.menu(dt: dt)
        if m.back {
            audio.menuSelect()
            closeChambersPage()
        }
    }

    private func updatePlaying(_ dt: Double) {
        let m = input.menu(dt: dt)

        if displayMode == .micro {
            let actions = activeBBCIconActions()
            if input.wasPressed(InputManager.K.leftBracket) {
                let fallback = 4 + (activeBBCIconActions().dropFirst(4).firstIndex(where: {
                    if case .morph(let f) = $0 { return f == engine.player.form }
                    return false
                }) ?? 0)
                let cur = bbcIconPointerIndex ?? fallback
                bbcIconPointerIndex = (cur + actions.count - 1) % actions.count
                audio.menuMove()
            }
            if input.wasPressed(InputManager.K.rightBracket) {
                let fallback = 4 + (activeBBCIconActions().dropFirst(4).firstIndex(where: {
                    if case .morph(let f) = $0 { return f == engine.player.form }
                    return false
                }) ?? 0)
                let cur = bbcIconPointerIndex ?? fallback
                bbcIconPointerIndex = (cur + 1) % actions.count
                audio.menuMove()
            }
            if let ptr = bbcIconPointerIndex, ptr < actions.count,
               input.wasPressed(InputManager.K.enter) || input.wasPressed(InputManager.K.ret) || input.wasPressed(InputManager.K.space) {
                let targetAction = actions[ptr]
                bbcIconPointerIndex = nil
                input.clearGameplayEdges()
                performBBCIconAction(targetAction)
                return
            }
            if let pt = input.consumeClick(),
               let hit = bbcIconRects.first(where: { $0.rect.contains(pt) }) {
                bbcIconPointerIndex = nil
                input.clearGameplayEdges()
                performBBCIconAction(hit.action)
                return
            }
        }

        if m.pause || input.consumeControllerPauseEdge() {
            if bbcIconPointerIndex != nil {
                bbcIconPointerIndex = nil
                return
            }
            togglePause()
            return
        }

        accumulator += dt
        while accumulator >= fixedStep {
            var ins = input.gameplayInput(
                dt: fixedStep,
                currentForm: engine.player.form,
                availableForms: engine.availableForms()
            )
            if let forced = pendingIconMorph {
                ins.morphTo = forced
                pendingIconMorph = nil
            }
            engine.update(dt: fixedStep, input: ins)
            drainEvents()
            accumulator -= fixedStep
        }
    }

    private func drainEvents() {
        for ev in engine.consumeEvents() {
            audio.handle(ev)
            switch ev {
            case .morph(let form, let pos):
                let c: RGBA = switch form {
                case .wizard: color(0.45, 0.72, 1.0)
                case .cat:    color(0.95, 0.74, 0.25)
                case .monkey: color(0.88, 0.56, 0.26)
                case .duck:   color(0.32, 0.92, 0.62)
                }
                effects.morphSwirl(at: w(pos.x, pos.y - 18), col: c)
                input.rumble(intensity: 0.45, sharpness: 0.65, duration: 0.14)
            case .explosion(let pos):
                effects.burst(at: w(pos), color: color(1.0, 0.58, 0.18), count: 28, speed: 240)
                effects.flash(color(1.0, 0.68, 0.30), strength: 0.42)
                input.rumble(intensity: 0.92, sharpness: 0.35, duration: 0.32)
            case .pourWater(let pos), .growth(let pos):
                effects.splash(at: w(pos), col: color(0.42, 0.88, 1.0))
            case .spellCollect(let pos):
                effects.burst(at: w(pos), color: color(0.45, 0.96, 1.0), count: 26, speed: 200)
                effects.flash(color(0.45, 0.95, 1.0), strength: 0.32)
                input.rumble(intensity: 0.70, sharpness: 0.85, duration: 0.24)
            case .teleportComplete(let pos):
                effects.burst(at: w(pos.x, pos.y - 24), color: color(0.65, 0.95, 1.0), count: 32, speed: 220)
            case .gateOpen(let pos), .axeChop(let pos):
                effects.burst(at: w(pos), color: color(0.95, 0.78, 0.38), count: 14, speed: 140)
                input.rumble(intensity: 0.55, sharpness: 0.50, duration: 0.18)
            default:
                break
            }
        }
    }

    // MARK: - Frame Rendering (Dual-Atlas Normal-Mapped HDR + Aspect-Preserving Resize)

    func buildFrame(_ frame: FrameData) {
        frame.reset()
        let W = max(1, Float(viewPoints.width)), H = max(1, Float(viewPoints.height))
        let a = arenaRect
        let viewW = Float(ImogenConfig.worldWidth) * W / max(1, Float(a.width))
        let viewH = Float(ImogenConfig.worldHeight) * H / max(1, Float(a.height))
        let camOffsetX = Float(ImogenConfig.worldWidth) * 0.5 + (Float(W * 0.5) - Float(a.midX)) * viewW / W
        let camOffsetY = Float(ImogenConfig.worldHeight) * 0.5 + (Float(H * 0.5) - Float(a.midY)) * viewH / H

        var shake = SIMD2<Float>.zero
        if engine.screenShake > 0 {
            shake = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * engine.screenShake * 4.5
        }
        let cam = SIMD2(camOffsetX, camOffsetY) + shake

        frame.worldXform = SIMD4(cam.x, cam.y, 2 / viewW, 2 / viewH)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)

        let topY = H - Float(a.maxY)
        frame.arenaNormRect = SIMD4(Float(a.minX) / W, topY / H, Float(a.width) / W, Float(a.height) / H)

        let lights = buildLightUniforms()
        var du = DungeonUniforms()
        du.cam = SIMD4(cam.x, cam.y, viewW, viewH)
        du.params = SIMD4(Float(time), Float(engine.currentLevelDef.theme.rawValue), Float(displayMode.rawValue), 0)
        du.arenaUV = SIMD4(Float(a.minX) / W, topY / H, Float(a.maxX) / W, (topY + Float(a.height)) / H)
        du.rockTint = themeRockTint(engine.currentLevelDef.theme)
        du.glowTint = themeGlowTint(engine.currentLevelDef.theme)
        du.lights = lights
        frame.dungeon = du

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        drawWorld(into: &world)
        if displayMode != .micro {
            effects.draw(into: &world)
        }

        if isTitle {
            drawTitle(into: &hud, W: W, H: H)
        } else if isVictory {
            drawHUD(into: &hud, W: W, H: H)
            drawVictory(into: &hud, W: W, H: H)
        } else {
            drawHUD(into: &hud, W: W, H: H)
            if isPaused && activePage == .none {
                drawPaused(into: &hud, W: W, H: H)
            }
        }

        switch activePage {
        case .manual:
            drawInstructions(into: &hud, W: W, H: H)
        case .controls:
            drawControlsPage(into: &hud, W: W, H: H)
        case .chambers:
            drawChambersPage(into: &hud, W: W, H: H)
        case .none:
            break
        }
        if controllerSession.showLowBatteryBanner {
            BBCOverlay.drawLowBatteryBanner(
                percent: controllerSession.lowBatteryToastPercent,
                time: time,
                viewWidth: W,
                viewHeight: H,
                into: &hud
            )
        }

        frame.world = world.items
        frame.hud = hud.items
        if stripRect.width > 0, hostViewSize.width > 0 {
            var strip = SpriteBatch(atlas: atlas)
            KeyStrip.draw(stripKeys(), into: &strip, strip: stripRect, hover: stripHover)
            frame.overlay = strip.items
            let vw = Float(hostViewSize.width), vh = Float(hostViewSize.height)
            frame.overlayXform = SIMD4(vw / 2, vh / 2, 2 / vw, 2 / vh)
        }
        let bloomAmt: Float = displayMode == .micro ? 0.0 : 0.14
        frame.composite.a = SIMD4(Float(displayMode.rawValue), bloomAmt, Float(time), fade)
        frame.composite.flash = displayMode == .micro ? .zero : effects.screenFlash
        frame.composite.arenaUV = du.arenaUV
    }

    private func themeRockTint(_ t: RoomTheme) -> RGBA {
        switch t {
        case .cathedralVault:  return RGBA(0.38, 0.28, 0.19, 1)
        case .floodedCistern:  return RGBA(0.28, 0.29, 0.21, 1)
        case .bellTower:       return RGBA(0.40, 0.24, 0.19, 1)
        case .alchemistCellar: return RGBA(0.42, 0.27, 0.16, 1)
        case .clockworkSpire:  return RGBA(0.34, 0.27, 0.21, 1)
        }
    }

    private func themeGlowTint(_ t: RoomTheme) -> RGBA {
        switch t {
        case .cathedralVault:  return color(0.95, 0.72, 0.38)
        case .floodedCistern:  return color(0.55, 0.85, 0.58)
        case .bellTower:       return color(1.0, 0.76, 0.36)
        case .alchemistCellar: return color(1.0, 0.58, 0.28)
        case .clockworkSpire:  return color(0.92, 0.78, 0.48)
        }
    }

    private func buildLightUniforms() -> LightUniforms {
        var u = LightUniforms()
        let sky0 = Float(engine.currentLevelDef.skylightX.first ?? 190)
        let sky1 = Float(engine.currentLevelDef.skylightX.dropFirst().first ?? 450)
        // Warm-neutral ambient key so Wizard indigo robes & crimson/gold props stay crisp and un-washed
        u.ambientAndSkylights = SIMD4(0.58, 0.54, 0.49, sky0)
        u.skylightExtra = SIMD4(sky1, Float(time), 0, 0)

        var list: [(SIMD4<Float>, SIMD4<Float>)] = []
        // Gentle warm personal key halo around hero without bleaching colors
        let pp = w(engine.player.pos.x, engine.player.pos.y - 32)
        let pCol = SIMD4<Float>(1.0, 0.90, 0.74, 1)
        list.append((SIMD4(pp.x, pp.y, 135, 0.38), pCol))

        for tAnchor in engine.torches {
            let flick: Float = tAnchor.flickers ? (0.86 + 0.14 * sinf(Float(time) * 9.3 + Float(tAnchor.pos.x))) : 1.0
            let wp = w(tAnchor.pos)
            list.append((SIMD4(wp.x, wp.y, Float(tAnchor.radius), tAnchor.intensity * flick),
                         SIMD4(tAnchor.r, tAnchor.g, tAnchor.b, 1)))
        }
        if !engine.spellCollected {
            let sp = w(engine.currentLevelDef.spellPos)
            list.append((SIMD4(sp.x, sp.y, 165, 1.35), SIMD4(0.35, 0.92, 1.0, 1)))
        } else {
            let tp = w(engine.currentLevelDef.teleportPos.x, engine.currentLevelDef.teleportPos.y - 26)
            list.append((SIMD4(tp.x, tp.y, 195, 1.55), SIMD4(0.45, 0.95, 1.0, 1)))
        }
        for fl in effects.lights {
            let k = max(0, fl.life / fl.maxLife)
            list.append((SIMD4(fl.p.x, fl.p.y, fl.radius, fl.intensity * k * k), SIMD4(fl.color.x, fl.color.y, fl.color.z, 1)))
        }

        let capped = Array(list.prefix(12))
        u.countModeFlip = SIMD4(Float(capped.count), Float(displayMode.rawValue), 0, 0)
        for (idx, item) in capped.enumerated() { u.setLight(idx, pos: item.0, col: item.1) }
        return u
    }

    // MARK: - World Layer

    private func drawWorld(into b: inout SpriteBatch) {
        let isMicro = displayMode == .micro
        let lit = !isMicro

        // Wall sconces behind architecture in Hi-Res mode
        if !isMicro {
            for torch in engine.torches {
                let wp = w(torch.pos)
                let frame = Int(time * 8 + torch.pos.x) % 2
                b.sprite("wallTorch\(frame)", x: wp.x, y: wp.y, w: 22, h: 38, lit: true, emissive: 0.75)
                b.sprite("dot", x: wp.x, y: wp.y + 8, w: 58, h: 58, color: glow(color(1, 0.62, 0.20), 0.20))
            }
        }

        // Solid stone masonry, timber beams, doors, trapdoors & timed gates
        for p in engine.platforms {
            if !p.solid && p.style != .timedGate { continue }
            if p.style == .timedGate && !isGateCurrentlyClosed(p) { continue }
            let r = p.rect
            switch p.style {
            case .stone, .timber, .brick, .breakable:
                if isMicro {
                    let isPerimeter = p.id.hasSuffix("_floor") || p.id.hasSuffix("_ceiling") ||
                                      p.id.hasSuffix("_wallL") || p.id.hasSuffix("_wallR") ||
                                      r.height > r.width
                    if isPerimeter {
                        let isVertical = r.height > r.width
                        let sprName = isVertical ? "bbc_wall_side" : "bbc_wall_lattice"
                        let tw = isVertical ? 16.0 : 32.0, th = 20.0
                        let cols = max(1, Int((r.width / tw).rounded(.up)))
                        let rows = max(1, Int((r.height / th).rounded(.up)))
                        let cw = r.width / Double(cols), ch = r.height / Double(rows)
                        for ry in 0..<rows {
                            for cx in 0..<cols {
                                let wp = w(r.minX + (Double(cx) + 0.5) * cw, r.minY + (Double(ry) + 0.5) * ch)
                                b.sprite(sprName, x: wp.x, y: wp.y, w: Float(cw), h: Float(ch), lit: false)
                            }
                        }
                    } else if p.style == .timber {
                        let count = max(1, Int((r.width / 64.0).rounded()))
                        let step = r.width / Double(count)
                        for k in 0..<count {
                            let wp = w(r.minX + (Double(k) + 0.5) * step, r.midY)
                            b.sprite("bbc_timber", x: wp.x, y: wp.y, w: Float(step), h: Float(r.height), lit: false)
                        }
                    } else {
                        // Authentic 1986 BBC Mode 4 rounded-endcap stippled horizontal platform (24px = 2x 12px)
                        let capW = min(24.0, r.width * 0.45)
                        let midW = max(0.0, r.width - capW * 2.0)
                        let hDraw: Float = 24
                        let lp = w(r.minX + capW * 0.5, r.midY)
                        b.sprite("bbc_plat_left", x: lp.x, y: lp.y, w: Float(capW), h: hDraw, lit: false)
                        if midW > 1 {
                            let count = max(1, Int((midW / 32.0).rounded()))
                            let step = midW / Double(count)
                            for k in 0..<count {
                                let mp = w(r.minX + capW + (Double(k) + 0.5) * step, r.midY)
                                b.sprite("bbc_plat_mid", x: mp.x, y: mp.y, w: Float(step), h: hDraw, lit: false)
                            }
                        }
                        let rp = w(r.maxX - capW * 0.5, r.midY)
                        b.sprite("bbc_plat_right", x: rp.x, y: rp.y, w: Float(capW), h: hDraw, lit: false)
                    }
                } else {
                    let spr: String = (p.style == .timber ? "tileTimber" : (p.style == .brick ? "tileBrick" : (p.style == .breakable ? "breakableFloor" : "tileStone")))
                    if r.width >= r.height {
                        let tileW = max(24.0, min(64.0, r.width))
                        let count = max(1, Int((r.width / tileW).rounded()))
                        let step = r.width / Double(count)
                        for k in 0..<count {
                            let wp = w(r.minX + (Double(k) + 0.5) * step, r.midY)
                            b.sprite(spr, x: wp.x, y: wp.y, w: Float(step + 1), h: Float(r.height), lit: lit, specular: 0.25)
                        }
                    } else {
                        let tileH = max(24.0, min(48.0, r.height))
                        let count = max(1, Int((r.height / tileH).rounded()))
                        let step = r.height / Double(count)
                        for k in 0..<count {
                            let wp = w(r.midX, r.minY + (Double(k) + 0.5) * step)
                            b.sprite(spr, x: wp.x, y: wp.y, w: Float(r.width), h: Float(step + 1), lit: lit, specular: 0.25)
                        }
                    }
                }

            case .trapdoor:
                let wp = w(r.midX, r.midY)
                b.sprite(isMicro ? "bbc_trapdoor" : "trapdoorClosed", x: wp.x, y: wp.y, w: Float(r.width), h: Float(r.height), lit: lit)

            case .doorWood, .doorIron, .timedGate:
                let wp = w(r.midX, r.midY)
                let spr = isMicro ? (p.style == .doorWood ? "bbc_doorWood" : "bbc_doorIron") : (p.style == .doorWood ? "doorWood" : "doorIron")
                b.sprite(spr, x: wp.x, y: wp.y, w: Float(r.width), h: Float(r.height), lit: lit, specular: 0.55)
            }
        }

        // Climbing Ropes & Grown Vines
        for rope in engine.ropes where rope.visible {
            if isMicro {
                let rp = w(rope.x, rope.topY + 9)
                b.sprite("bbc_rope_ring", x: rp.x, y: rp.y, w: 26, h: 18, lit: false)
                let startY = rope.topY + 18
                let len = max(8.0, rope.bottomY - startY)
                let count = max(1, Int((len / 16.0).rounded()))
                let step = len / Double(count)
                for k in 0..<count {
                    let wp = w(rope.x, startY + (Double(k) + 0.5) * step)
                    b.sprite("bbc_rope_seg", x: wp.x, y: wp.y, w: 12, h: Float(step), lit: false)
                }
            } else {
                let len = max(16.0, rope.bottomY - rope.topY)
                let count = max(1, Int((len / 48.0).rounded()))
                let step = len / Double(count)
                for k in 0..<count {
                    let wp = w(rope.x, rope.topY + (Double(k) + 0.5) * step)
                    b.sprite("ropeSegment", x: wp.x, y: wp.y, w: 14, h: Float(step + 2), lit: true)
                }
            }
        }

        // Exit Teleport Archway
        let tp = w(engine.currentLevelDef.teleportPos.x, engine.currentLevelDef.teleportPos.y - (isMicro ? 28 : 36))
        if !isMicro {
            let glowK: Float = engine.spellCollected ? (0.65 + 0.25 * sinf(Float(time) * 5)) : 0.14
            b.sprite("dot", x: tp.x, y: tp.y, w: 96, h: 112, color: glow(color(0.35, 0.92, 1.0), glowK))
        }
        b.sprite(isMicro ? "bbc_portal" : "portalVortex", x: tp.x, y: tp.y, w: isMicro ? 48 : 60, h: isMicro ? 60 : 74,
                 color: isMicro ? RGBA(1, 1, 1, 1) : (engine.spellCollected ? RGBA(1, 1, 1, 1) : RGBA(0.55, 0.60, 0.72, 0.95)),
                 lit: lit, emissive: engine.spellCollected ? 0.55 : 0.08)

        // Spell Fragment Diamond
        if !engine.spellCollected {
            let bob = isMicro ? Float(0) : sinf(Float(time) * 3.0) * 3.0
            let sp = w(engine.currentLevelDef.spellPos) + SIMD2(0, bob)
            if !isMicro {
                b.sprite("flare", x: sp.x, y: sp.y, w: 60, h: 60, color: glow(color(0.38, 0.92, 1.0), 0.72))
            }
            b.sprite(isMicro ? "bbc_spell" : "spellFragment", x: sp.x, y: sp.y, w: isMicro ? 28 : 36, h: isMicro ? 28 : 44,
                     lit: lit, emissive: 0.85, specular: 0.95)
        }

        // World Puzzle Props
        for prop in engine.props {
            drawProp(prop, isMicro: isMicro, into: &b)
        }

        // Carryable Inventory Items on Ground
        for item in engine.items where item.visible && !item.collected {
            let wp = w(item.pos.x, item.pos.y - (isMicro ? 14 : 17))
            if !isMicro {
                b.sprite("dot", x: wp.x, y: wp.y, w: 42, h: 42, color: glow(color(0.95, 0.84, 0.48), 0.18))
            }
            let spr = isMicro ? bbcSpriteKey(for: item.kind) : item.kind.rawValue
            let sz: Float = isMicro ? 28 : 34
            b.sprite(spr, x: wp.x, y: wp.y, w: sz, h: sz, lit: lit, specular: 0.55)
        }

        // Projectiles
        for pr in engine.projectiles where pr.alive {
            let wp = w(pr.pos)
            let ang = atan2f(Float(-pr.vel.y), Float(pr.vel.x))
            let spr = switch pr.kind {
            case .arrow: isMicro ? "bbc_arrowShot" : "arrowShot"
            case .bullet: isMicro ? "bbc_bulletShot" : "bulletShot"
            case .ring: isMicro ? "bbc_metalRing" : "metalRing"
            case .firework: isMicro ? "bbc_firework" : "fireworkRocket"
            case .cannonball: isMicro ? "bbc_cannonball" : "cannonball"
            }
            b.sprite(spr, x: wp.x, y: wp.y, w: pr.kind == .arrow ? 24 : (isMicro && pr.kind == .bullet ? 10 : 18),
                     h: pr.kind == .arrow ? 10 : (isMicro && pr.kind == .bullet ? 10 : 18),
                     rotation: pr.kind == .arrow ? ang : 0, lit: lit, emissive: 0.45)
        }

        // Imogen (4 Forms)
        drawPlayer(isMicro: isMicro, into: &b)
    }

    private func isGateCurrentlyClosed(_ p: PlatformTile) -> Bool {
        if !p.solid { return false }
        if p.style == .timedGate && p.cyclePeriod > 0 {
            if engine.clockFreezeTimer > 0 { return false }
            let ph = (engine.levelTime + p.cycleOffset).truncatingRemainder(dividingBy: p.cyclePeriod)
            return ph < (p.cyclePeriod * 0.55)
        }
        return true
    }

    private func bbcSpriteKey(for item: ItemKind) -> String {
        "bbc_\(item.rawValue)"
    }

    private func drawProp(_ prop: PropInstance, isMicro: Bool, into b: inout SpriteBatch) {
        let lit = !isMicro
        let flip: Float = prop.facing == .left ? -1 : 1
        let wp = w(prop.pos.x, prop.pos.y - prop.size.y * 0.5)
        switch prop.kind {
        case .balloonChair:
            if prop.state == 0 {
                let bh: Float = isMicro ? 58 : 94
                let bw: Float = isMicro ? 40 : 42
                b.sprite(isMicro ? "bbc_balloonChair" : "balloonChair", x: wp.x, y: wp.y + (isMicro ? 0 : 20), w: bw, h: bh, lit: lit)
            }
        case .babyObstacle:
            if prop.state == 0 {
                b.sprite(isMicro ? "bbc_babyObstacle" : "babyObstacle", x: wp.x, y: wp.y + (isMicro ? 0 : 4), w: isMicro ? 40 : 48, h: isMicro ? 46 : 52, lit: lit)
            }
        case .waterBucket:
            b.sprite(isMicro ? "bbc_waterBucket" : "waterBucket", x: wp.x, y: wp.y, w: isMicro ? 38 : 42, h: isMicro ? 44 : 44, lit: lit)
        case .poisonDrip:
            b.sprite(isMicro ? "bbc_poisonDrip" : "poisonDrip", x: wp.x, y: wp.y, w: isMicro ? 30 : 42, h: isMicro ? 26 : 46, lit: lit, emissive: 0.35)
        case .vinePlant:
            let spr = isMicro ? (prop.state >= 2 ? "bbc_vineGrown" : "bbc_vineSmall") : (prop.state >= 2 ? "vineGrown" : "vineSmall")
            b.sprite(spr, x: wp.x, y: wp.y, w: 42, h: prop.state >= 2 ? 68 : 48, lit: lit)
        case .dogWhippet:
            if prop.state < 3 {
                // whippet image & bbc_whippet both naturally face LEFT
                let dirW: Float = prop.facing == .left ? (isMicro ? 64 : 78) : (isMicro ? -64 : -78)
                b.sprite(isMicro ? "bbc_whippet" : "whippetGuard", x: wp.x, y: wp.y + (isMicro ? 0 : 4), w: dirW, h: isMicro ? 46 : 54, lit: lit)
            }
        case .dogBowl:
            b.sprite(isMicro ? "bbc_dogBowl" : "dogBowl", x: wp.x, y: wp.y, w: 38, h: 24, lit: lit)
        case .signSpeak:
            b.sprite(isMicro ? "bbc_signSpeak" : "signSpeak", x: wp.x, y: wp.y, w: isMicro ? 48 : 54, h: isMicro ? 38 : 58, lit: lit)
        case .signGnu:
            if prop.state == 0 {
                b.sprite(isMicro ? "bbc_signGnu" : "signGnu", x: wp.x, y: wp.y, w: isMicro ? 58 : 62, h: isMicro ? 54 : 50, lit: lit)
            }
        case .tntBarrel:
            if prop.state == 0 {
                b.sprite(isMicro ? "bbc_tntBarrel" : "tntBarrel", x: wp.x, y: wp.y + (isMicro ? 0 : 3), w: isMicro ? 42 : 44, h: isMicro ? 46 : 50, lit: lit)
            }
        case .powderPile:
            if prop.state >= 1 {
                b.sprite(isMicro ? "bbc_powderPile" : "powderPile", x: wp.x, y: wp.y, w: 42, h: 26, lit: lit)
            }
        case .brazier:
            b.sprite(isMicro ? "bbc_brazier" : "brazier", x: wp.x, y: wp.y, w: isMicro ? 32 : 42, h: isMicro ? 38 : 50, lit: lit, emissive: 0.75)
        case .bellMounted:
            b.sprite(isMicro ? "bbc_bellMounted" : "bellMounted", x: wp.x, y: wp.y, w: 46, h: 52, lit: lit, specular: 0.8)
        case .magnetBlock:
            b.sprite(isMicro ? "bbc_magnetBlock" : "magnetBlock", x: wp.x, y: wp.y, w: isMicro ? 32 : 42, h: isMicro ? 26 : 42, lit: lit)
        case .hookSlot:
            b.sprite(isMicro ? (prop.state >= 1 ? "bbc_hookRing" : "bbc_hookEmpty") : (prop.state >= 1 ? "hookRing" : "hookEmpty"),
                     x: wp.x, y: wp.y, w: isMicro ? 26 : 36, h: isMicro ? 34 : 44, lit: lit)
        case .appleTree:
            b.sprite(isMicro ? "bbc_appleTree" : "appleTree", x: wp.x, y: wp.y + (isMicro ? 0 : 12), w: isMicro ? 64 : 102, h: isMicro ? 82 : 104, lit: lit)
        case .hamsterRunner:
            if prop.state == 0 {
                b.sprite(isMicro ? "bbc_hamsterRunner" : "hamsterRunner", x: wp.x, y: wp.y, w: (isMicro ? 36 : 42) * flip, h: isMicro ? 28 : 34, lit: lit)
            }
        case .hangingWeight:
            if prop.state != 3 {
                b.sprite(isMicro ? "bbc_hangingWeight" : "hangingWeight", x: wp.x, y: wp.y, w: isMicro ? 44 : 42, h: isMicro ? 42 : 48, lit: lit, specular: 0.65)
            }
        case .tulipPlot:
            b.sprite(isMicro ? (prop.state >= 2 ? "bbc_vineGrown" : "bbc_tulipPlot") : (prop.state >= 2 ? "tulipGiant" : "tulipPlot"),
                     x: wp.x, y: prop.state >= 2 ? wp.y + 22 : wp.y,
                     w: 46, h: prop.state >= 2 ? 68 : 28, lit: lit)
        case .baboonKeeper:
            b.sprite(isMicro ? "bbc_baboon" : "baboonPull", x: wp.x, y: wp.y + (isMicro ? 0 : 6), w: isMicro ? 52 : 66, h: isMicro ? 52 : 64, lit: lit)
        case .seesawCatapult:
            b.sprite(isMicro ? "bbc_seesawCatapult" : "seesawCatapult", x: wp.x, y: wp.y, w: 96, h: 34, lit: lit)
        case .eggRelic:
            if prop.state == 0 {
                b.sprite(isMicro ? "bbc_eggRelic" : "eggRelic", x: wp.x, y: wp.y + (isMicro ? 0 : 5), w: isMicro ? 26 : 36, h: isMicro ? 32 : 44, lit: lit, emissive: 0.45, specular: 0.85)
            }
        case .fuseSocket:
            b.sprite(isMicro ? "bbc_fuseSocket" : (prop.state >= 1 ? "bowlPowder" : "fuseSocket"), x: wp.x, y: wp.y, w: 42, h: 30, lit: lit)
        case .clockMechanism:
            b.sprite(isMicro ? "bbc_clockMechanism" : "clockMechanism", x: wp.x, y: wp.y + (isMicro ? 0 : 5), w: isMicro ? 56 : 48, h: isMicro ? 58 : 54, lit: lit, specular: 0.75)
        }
    }

    private func drawPlayer(isMicro: Bool, into b: inout SpriteBatch) {
        let p = engine.player
        let s = p.form.hitSize
        let facingSign: Float = p.facing == .left ? -1 : 1
        let lit = !isMicro

        let drawW: Float
        let drawH: Float
        let spr: String
        var xOffset: Double = 0
        switch p.form {
        case .wizard:
            if isMicro {
                drawW = 44 * facingSign
                drawH = 64
                if p.castTimer > 0 {
                    spr = "bbc_wizard_cast"
                } else if abs(p.vel.x) > 8 {
                    let f = Int(p.walkCycle) % 4
                    spr = "bbc_wizard_walk\(f)"
                } else {
                    spr = "bbc_wizard_idle"
                }
            } else {
                // Preserve exact 172:176 hero ratio at 84px height so boots, cloak & outstretched staff never distort or clip
                drawW = 82 * facingSign
                drawH = 84
                if p.castTimer > 0 {
                    spr = "wizardCast"
                } else if !p.onGround {
                    spr = "wizardJump"
                } else if wizardTurnTimer > 0 {
                    spr = "wizardTurn"
                } else if abs(p.vel.x) > 8 {
                    let f = Int(p.walkCycle) % 6
                    spr = "wizardWalk\(f)"
                } else {
                    spr = "wizardIdle"
                }
            }

        case .cat:
            if isMicro {
                drawW = 56 * facingSign
                drawH = 40
                if !p.onGround {
                    spr = "bbc_cat_leap"
                } else if abs(p.vel.x) > 8 {
                    let f = Int(p.walkCycle * 0.5) % 4
                    spr = "bbc_cat_run\(f)"
                } else {
                    spr = "bbc_cat_idle"
                }
            } else {
                drawW = 72 * facingSign
                drawH = 48
                if !p.onGround {
                    spr = (p.vel.y < 35.0) ? "catLeap" : "catFall"
                } else if abs(p.vel.x) > 8 {
                    let f = Int(p.walkCycle) % 8
                    spr = "catRun\(f)"
                } else if catStillTimer >= 2.15 {
                    spr = "catRest"
                } else if catStillTimer >= 1.80 {
                    spr = "catSit"
                } else {
                    spr = "catIdle"
                }
            }

        case .monkey:
            if isMicro {
                drawW = 44 * facingSign
                drawH = 48
                if p.onRopeId != nil {
                    let f = Int(p.climbCycle) % 2
                    spr = "bbc_monkey_climb\(f)"
                } else if abs(p.vel.x) > 8 {
                    let f = Int(p.walkCycle) % 4
                    spr = "bbc_monkey_walk\(f)"
                } else {
                    spr = "bbc_monkey_idle"
                }
            } else if p.onRopeId != nil {
                let f = Int(p.climbCycle * 1.4) % 4
                spr = "monkeyClimb\(f)"
                drawW = 52 * facingSign
                drawH = 62
                // Shift body away from grip hand so fingertips & toes clamp dead-center onto the rope
                xOffset = -Double(facingSign) * 20.0
            } else if !p.onGround {
                spr = "monkeyJump"
                drawW = 68 * facingSign
                drawH = 52
            } else if abs(p.vel.x) > 8 {
                let f = Int(p.walkCycle) % 4
                spr = "monkeyWalk\(f)"
                drawW = 66 * facingSign
                drawH = 50
            } else {
                spr = "monkeyIdle"
                drawW = 66 * facingSign
                drawH = 50
            }

        case .duck:
            if isMicro {
                drawW = 46 * facingSign
                drawH = 44
                let f = p.flapTimer > 0 ? 1 : (Int(time * 7) % 2)
                spr = "bbc_duck_fly\(f)"
            } else {
                // Preserve exact 172:160 wingbeat sheet ratio so full upstroke/downstroke wingtips & webbed feet stay unclipped
                drawW = 74 * facingSign
                drawH = 68
                let f = Int(duckWingPhase) % 6
                spr = "duckFly\(f)"
            }
        }

        let centerPos = w(p.pos.x + xOffset, p.pos.y - Double(drawH) * 0.5 + 2)
        b.sprite(spr, x: centerPos.x, y: centerPos.y, w: drawW, h: drawH, lit: lit, specular: 0.38)
        _ = s

        // Render held item slightly beside Wizard hand
        if p.form == .wizard, let held = p.carrying {
            let hp = w(p.pos.x + Double(p.facing.rawValue) * 18, p.pos.y - 34)
            b.sprite(isMicro ? bbcSpriteKey(for: held) : held.rawValue, x: hp.x, y: hp.y, w: 22, h: 22, lit: lit)
        }
    }

    // MARK: - HUD & Overlays

    private let black = RGBA(0, 0, 0, 1)
    private let gold = color(0.95, 0.82, 0.44)
    private let cyan = color(0.42, 0.90, 1.0)
    private let grey = color(0.62, 0.68, 0.80)
    private var headStyle: FontStyle { isMicro ? .mono : .display }
    private var bodyStyle: FontStyle { isMicro ? .mono : .body }
    private var cardBg: RGBA { isMicro ? black : RGBA(0.02, 0.03, 0.06, 0.90) }
    private var panelBg: RGBA { isMicro ? black : RGBA(0, 0, 0, 0.74) }
    private var pageBg: RGBA { isMicro ? black : color(0.02, 0.016, 0.03) }

    private func backing(_ h: inout SpriteBatch, cx: Float, y: Float, w: Float, size: Float, s: Float) {
        h.rect(x: cx - w / 2 - 14 * s, y: y - 0.45 * size - 4 * s, w: w + 28 * s, h: size * 1.45 + 8 * s, color: panelBg)
    }

    private func drawHiResBands(into h: inout SpriteBatch, W: Float, H: Float, s: Float, titleMode: Bool = false) {
        let topBand: Float = 48 * s, bottomBand: Float = 44 * s
        h.rect(x: 0, y: H - topBand, w: W, h: topBand, color: black)
        h.rect(x: 0, y: 0, w: W, h: bottomBand, color: black)
        let y = H - 31 * s
        let sz = 18 * s, track: Float = 1.5 * s
        let white = color(0.97, 0.98, 1.0)
        let cleared = engine.progress.data.clearedLevels.count

        func pair(_ label: String, _ val: String, _ x: Float, _ align: TextAlign, _ lc: RGBA, _ vc: RGBA = white) {
            let lw = h.textWidth(label + "  ", size: sz, style: .display, tracking: track)
            let total = lw + h.textWidth(val, size: sz, style: .display, tracking: track)
            let x0 = align == .left ? x : (align == .center ? x - total / 2 : x - total)
            h.text(label, x: x0, y: y, size: sz, style: .display, color: lc, tracking: track)
            h.text(val, x: x0 + lw, y: y, size: sz, style: .display, color: vc, tracking: track)
        }

        if titleMode {
            pair("IMOGEN", "16 CHAMBERS", 28 * s, .left, gold, cyan)
            pair("SPELLS", "\(cleared)/16", W * 0.5, .center, gold)
            pair("CHANGES", "\(ImogenConfig.initialChanges)", W - 28 * s, .right, cyan)
        } else {
            pair("CHAMBER \(engine.currentLevelDef.number)/16", engine.currentLevelDef.title, 28 * s, .left, gold, cyan)
            pair("SPELLS", "\(cleared)/16", W * 0.5, .center, gold)
            let chCol = engine.changesRemaining < 20 ? color(1.0, 0.38, 0.30) : white
            pair("CHANGES", "\(engine.changesRemaining)", W - 28 * s, .right, cyan, chCol)
        }
    }

    private func drawHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        if isMicro {
            drawBBCMicroTopHUD(into: &h, W: W, H: H)
            return
        }

        let s = H / 768
        let a = arenaRect
        drawHiResBands(into: &h, W: W, H: H, s: s)

        let activePadFamily: InputManager.ControllerFamily = debugControllerFamily ??
            ((input.lastDevice == .controller || input.controllerFamily != .none) ? input.controllerFamily : .none)

        // Bottom band: 4 form pills on left, carried item on right
        let forms: [(ImogenForm, String, String)] = switch activePadFamily {
        case .playstation:
            [(.wizard, "wizardIdle", "△"), (.cat, "catIdle", "○"),
             (.monkey, "monkeyIdle", "□"), (.duck, "duckFly0", "✕")]
        case .xbox, .generic:
            [(.wizard, "wizardIdle", "Y"), (.cat, "catIdle", "B"),
             (.monkey, "monkeyIdle", "X"), (.duck, "duckFly0", "A")]
        case .none:
            [(.wizard, "wizardIdle", "1"), (.cat, "catIdle", "2"),
             (.monkey, "monkeyIdle", "3"), (.duck, "duckFly0", "4")]
        }
        let pillW: Float = 132 * s, pillH: Float = 30 * s, gap: Float = 8 * s
        let pillY: Float = 7 * s
        let startX: Float = 28 * s
        let available = engine.availableForms()

        for (i, (form, icon, keyStr)) in forms.enumerated() {
            let px = startX + Float(i) * (pillW + gap)
            let active = engine.player.form == form
            let unlocked = available.contains(form)
            let bg = active ? RGBA(0.14, 0.30, 0.45, 0.95) : RGBA(0.08, 0.11, 0.17, 0.90)
            h.rect(x: px, y: pillY, w: pillW, h: pillH, color: bg)
            if active {
                h.rect(x: px, y: pillY + pillH - 2 * s, w: pillW, h: 2 * s, color: cyan)
                h.rect(x: px, y: pillY, w: pillW, h: 2 * s, color: cyan)
            }
            let (iw, ih): (Float, Float) = switch form {
            case .wizard: (22 * s, 23 * s)
            case .cat:    (24 * s, 16 * s)
            case .monkey: (22 * s, 18 * s)
            case .duck:   (22 * s, 20 * s)
            }
            h.sprite(icon, x: px + 20 * s, y: pillY + pillH * 0.5, w: iw, h: ih,
                     color: unlocked ? RGBA(1, 1, 1, 1) : RGBA(0.35, 0.35, 0.45, 0.40))
            h.text(keyStr, x: px + 40 * s, y: pillY + 9 * s, size: 11 * s, style: .mono, align: .left,
                   color: unlocked ? gold : grey * 0.45)
            h.text(form.displayName, x: px + 56 * s, y: pillY + 9 * s, size: 11.5 * s, style: .body, align: .left,
                   color: active ? cyan : (unlocked ? color(0.95, 0.96, 0.98) : grey * 0.45))
        }

        // Right carrying pill
        let carryW: Float = 244 * s, carryX = W - 28 * s - carryW
        h.rect(x: carryX, y: pillY, w: carryW, h: pillH, color: RGBA(0.08, 0.11, 0.17, 0.90))
        if let held = engine.player.carrying {
            h.sprite(held.rawValue, x: carryX + 22 * s, y: pillY + pillH * 0.5, w: 22 * s, h: 22 * s)
            h.text(held.label, x: carryX + 42 * s, y: pillY + 9 * s, size: 12 * s, style: .body, align: .left, color: gold)
        } else {
            h.text("CARRYING: EMPTY", x: carryX + carryW * 0.5, y: pillY + 9 * s, size: 11.5 * s, style: .body, align: .center, color: grey * 0.7)
        }

        if let sel = (input.morphWheelOpen ? (input.morphWheelSelection ?? engine.player.form) : debugMorphWheelSelection) {
            drawMorphWheel(selection: sel, family: activePadFamily, into: &h, a: a, s: s)
        }
        if input.resetHoldProgress > 0.05 {
            drawResetHoldBar(progress: input.resetHoldProgress, into: &h, W: W, a: a, s: s)
        }
        if engine.statusBannerTimer > 0 {
            drawStatusBanner(engine.statusBannerText, into: &h, W: W, a: a, s: s)
        }
    }

    private func drawMorphWheel(selection: ImogenForm, family: InputManager.ControllerFamily, into h: inout SpriteBatch, a: CGRect, s: Float) {
        let cx = Float(a.midX)
        let cy = Float(a.midY) + 18 * s
        let radius: Float = 130 * s
        let available = engine.availableForms()
        let isPS = family == .playstation

        // Soft arcane dark aura behind wheel
        h.sprite("dot", x: cx, y: cy, w: 380 * s, h: 380 * s, color: RGBA(0.01, 0.02, 0.05, 0.90))
        h.sprite("ring", x: cx, y: cy, w: radius * 2.0, h: radius * 2.0, color: RGBA(0.45, 0.86, 1.0, 0.36))

        let slices: [(ImogenForm, String, Float, Float, String)] = [
            (.wizard, "wizardIdle", 0, radius, isPS ? "UP · △" : "UP · Y"),
            (.cat, "catIdle", -radius, 0, isPS ? "LEFT · ○" : "LEFT · B"),
            (.monkey, "monkeyIdle", radius, 0, isPS ? "RIGHT · □" : "RIGHT · X"),
            (.duck, "duckFly0", 0, -radius, isPS ? "DOWN · ✕" : "DOWN · A"),
        ]

        for (form, icon, dx, dy, hintGlyph) in slices {
            let mx = cx + dx
            let my = cy + dy
            let isSel = (form == selection)
            let isCur = (form == engine.player.form)
            let unlocked = available.contains(form)
            let boxW: Float = 96 * s, boxH: Float = 84 * s

            let bgCol: RGBA = if isSel && unlocked {
                RGBA(0.14, 0.36, 0.52, 0.96)
            } else if isCur {
                RGBA(0.10, 0.16, 0.24, 0.92)
            } else {
                RGBA(0.04, 0.06, 0.10, 0.90)
            }
            h.rect(x: mx - boxW * 0.5, y: my - boxH * 0.5, w: boxW, h: boxH, color: bgCol)
            if isSel {
                h.sprite("ring", x: mx, y: my, w: boxW + 10 * s, h: boxH + 10 * s,
                         color: unlocked ? color(0.45, 0.96, 1.0) : color(0.95, 0.42, 0.32))
            }
            let (mW, mH): (Float, Float) = switch form {
            case .wizard: (46 * s, 48 * s)
            case .cat:    (52 * s, 34 * s)
            case .monkey: (48 * s, 38 * s)
            case .duck:   (46 * s, 43 * s)
            }
            h.sprite(icon, x: mx, y: my + 9 * s, w: mW, h: mH,
                     color: unlocked ? RGBA(1, 1, 1, 1) : RGBA(0.35, 0.35, 0.45, 0.40))
            h.text(form.displayName, x: mx, y: my - 21 * s, size: 11 * s, style: .body, align: .center,
                   color: isSel ? color(1, 1, 1) : (unlocked ? color(0.84, 0.90, 0.98) : color(0.45, 0.48, 0.56)))
            h.text(unlocked ? hintGlyph : "LOCKED", x: mx, y: my - 35 * s, size: 9.5 * s, style: .mono, align: .center,
                   color: unlocked ? color(0.95, 0.82, 0.44) : color(0.85, 0.38, 0.32))
        }

        let sameOrLocked = (selection == engine.player.form) || !available.contains(selection)
        let centerMsg = sameOrLocked ? "CANCEL (0 COST)" : "RELEASE -> \(selection.displayName)"
        h.rect(x: cx - 72 * s, y: cy - 22 * s, w: 144 * s, h: 46 * s, color: RGBA(0.03, 0.05, 0.09, 0.96))
        h.text("MORPH WHEEL", x: cx, y: cy + 7 * s, size: 11.5 * s, style: .body, align: .center, color: color(0.95, 0.84, 0.48))
        h.text(centerMsg, x: cx, y: cy - 11 * s, size: 10.5 * s, style: .mono, align: .center,
               color: sameOrLocked ? color(0.76, 0.82, 0.90) : color(0.45, 0.96, 1.0))
    }

    private func drawResetHoldBar(progress: Float, into h: inout SpriteBatch, W: Float, a: CGRect, s: Float) {
        let bw: Float = 260 * s
        let x0 = W * 0.5 - bw * 0.5
        let y0 = Float(a.minY) + 64 * s
        h.rect(x: x0 - 8, y: y0 - 12 * s, w: bw + 16, h: 36 * s, color: RGBA(0.04, 0.02, 0.02, 0.90))
        h.rect(x: x0, y: y0 - 6 * s, w: bw * max(0.02, min(1, progress)), h: 6 * s, color: color(1.0, 0.48, 0.30))
        h.text("HOLD TO RESET ROOM...", x: W * 0.5, y: y0 + 6 * s, size: 11 * s, style: .mono, align: .center, color: color(1.0, 0.82, 0.72))
    }

    private func drawBBCMicroTopHUD(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let a = arenaRect
        h.rect(x: 0, y: H - 96 * s, w: W, h: 96 * s, color: black)
        h.rect(x: 0, y: 0, w: W, h: 28 * s, color: black)

        // Scale factor from native 320px BBC Mode 4 row width to arena width
        let pxScale = Float(a.width) / 320.0
        let barY = Float(a.maxY) + 12.5 * pxScale
        let iconBoxW = 19 * pxScale
        let iconBoxH = 19 * pxScale
        let boxStep = 20 * pxScale

        bbcIconRects = []
        var iconCenters: [CGFloat] = []

        // Left action/system icons: [Disc] [Music] [?] [!]
        let musicKey = muted ? "bbc_ico_music_off" : "bbc_ico_music"
        let leftIcons: [(String, BBCIconAction)] = [
            ("bbc_ico_info", .saveDisc),
            (musicKey, .toggleMusic),
            ("bbc_ico_help", .chambers),
            ("bbc_ico_warn", .chambers)
        ]
        let leftStartX = Float(a.minX) + 10 * pxScale
        for (idx, (key, action)) in leftIcons.enumerated() {
            let cx = leftStartX + Float(idx) * boxStep
            iconCenters.append(CGFloat(cx))
            bbcIconRects.append((action, CGRect(x: CGFloat(cx - iconBoxW * 0.5), y: CGFloat(barY - iconBoxH * 0.5),
                                                width: CGFloat(iconBoxW), height: CGFloat(iconBoxH))))
            h.sprite("bbc_ico_box", x: cx, y: barY, w: iconBoxW, h: iconBoxH, lit: false)
            let iw: Float = (idx == 3 ? 6 : (idx == 2 ? 10 : (idx == 1 ? 13 : 11))) * pxScale
            let ih: Float = (idx == 0 ? 11 : (idx == 1 ? 14 : 13)) * pxScale
            h.sprite(key, x: cx, y: barY, w: iw, h: ih, lit: false)
        }

        // Center morph icons in exact 1, 2, 3, 4 key order: [1: WIZARD] [2: CAT] [3: MONKEY] (+ [4: DUCK])
        var forms: [(ImogenForm, String, Float, Float)] = [
            (.wizard, "bbc_ico_wizard", 15, 16),
            (.cat, "bbc_ico_cat", 11, 12),
            (.monkey, "bbc_ico_monkey", 14, 12)
        ]
        if engine.availableForms().contains(.duck) {
            forms.append((.duck, "bbc_ico_duck", 15, 14))
        }
        let formsStartX = Float(a.minX) + 110 * pxScale
        let handTargetForm = (input.morphWheelOpen ? input.morphWheelSelection : debugMorphWheelSelection) ?? engine.player.form
        var activeFormCenterX = CGFloat(formsStartX)
        for (idx, (form, key, kw, kh)) in forms.enumerated() {
            let cx = formsStartX + Float(idx) * boxStep
            iconCenters.append(CGFloat(cx))
            bbcIconRects.append((.morph(form), CGRect(x: CGFloat(cx - iconBoxW * 0.5), y: CGFloat(barY - iconBoxH * 0.5),
                                                      width: CGFloat(iconBoxW), height: CGFloat(iconBoxH))))
            h.sprite("bbc_ico_box", x: cx, y: barY, w: iconBoxW, h: iconBoxH, lit: false)
            h.sprite(key, x: cx, y: barY, w: kw * pxScale, h: kh * pxScale, lit: false)
            if form == handTargetForm {
                activeFormCenterX = CGFloat(cx)
            }
        }

        let pointerX: Float
        if let ptr = bbcIconPointerIndex, ptr < iconCenters.count {
            pointerX = Float(iconCenters[ptr])
        } else {
            pointerX = Float(activeFormCenterX)
        }
        // Down-left pointing hand points cleanly onto the selected box top edge
        h.sprite("bbc_ico_hand", x: pointerX + 4 * pxScale, y: barY + 17 * pxScale,
                 w: 18 * pxScale, h: 13 * pxScale, lit: false)

        // Held item subtle indicator if carrying
        if let held = engine.player.carrying {
            let hx = Float(a.minX) + 216 * pxScale
            h.sprite("bbc_ico_box", x: hx, y: barY, w: iconBoxW, h: iconBoxH, lit: false)
            h.sprite(bbcSpriteKey(for: held), x: hx, y: barY, w: 14 * pxScale, h: 14 * pxScale, lit: false)
        }

        // Right counter pill with authentic BBC slanted bold digits
        let pillX = Float(a.maxX) - 20 * pxScale
        h.sprite("bbc_hud_pill", x: pillX, y: barY, w: 28 * pxScale, h: 11 * pxScale, lit: false)
        let digits = String(max(0, min(999, engine.changesRemaining))).map { String($0) }
        let digitSpacing = 7.5 * pxScale
        let dStartX = pillX - Float(digits.count - 1) * digitSpacing * 0.5
        for (i, dStr) in digits.enumerated() {
            h.sprite("bbc_digit_\(dStr)", x: dStartX + Float(i) * digitSpacing, y: barY,
                     w: 7 * pxScale, h: 7 * pxScale, lit: false)
        }

        // Quiet chamber subtitle at very bottom bezel, or clean word-wrapped Mode 4/7 box for longer hints
        if engine.statusBannerTimer > 0 && !engine.statusBannerText.isEmpty {
            let msg = engine.statusBannerText
            let titleSz = max(12, min(18, 8.5 * pxScale))
            if h.textWidth(msg, size: titleSz, style: .mono) <= Float(a.width) * 0.90 && !msg.hasPrefix("[") {
                h.text(msg, x: Float(a.midX), y: max(6, Float(a.minY) * 0.5 - 5 * s),
                       size: titleSz, style: .mono, align: .center, color: RGBA(1.0, 0.98, 0.22, 1))
            } else {
                let sz = max(11.5, min(15, 5.4 * pxScale))
                let maxLineW = Float(a.width) * 0.86
                let wrapped = wrapText(msg, maxWidth: maxLineW, size: sz, style: .mono, batch: h)
                let lineH = sz * 1.42
                let maxActualW = wrapped.map { h.textWidth($0, size: sz, style: .mono) }.max() ?? 120
                let bw = min(Float(a.width) * 0.94, max(240, maxActualW + 34))
                let bh = Float(wrapped.count) * lineH + 18
                let bx = Float(a.midX) - bw * 0.5
                let by = Float(a.minY) + 14
                h.rect(x: bx, y: by, w: bw, h: bh, color: RGBA(0, 0, 0, 0.94))
                let borderC = RGBA(0.35, 0.96, 1.0, 1)
                h.rect(x: bx, y: by + bh - 2, w: bw, h: 2, color: borderC)
                h.rect(x: bx, y: by, w: bw, h: 2, color: borderC)
                h.rect(x: bx, y: by, w: 2, h: bh, color: borderC)
                h.rect(x: bx + bw - 2, y: by, w: 2, h: bh, color: borderC)
                let firstBaseline = by + bh - 12 - sz * 0.85
                for (i, line) in wrapped.enumerated() {
                    h.text(line, x: Float(a.midX), y: firstBaseline - Float(i) * lineH,
                           size: sz, style: .mono, align: .center, color: RGBA(1.0, 0.98, 0.22, 1))
                }
            }
        } else {
            let entry = ImogenEngine.passwordEntry(forLevel: engine.currentLevelDef.number)
            h.text("\(entry.code) · \(engine.currentLevelDef.title)", x: Float(a.midX), y: 8 * s,
                   size: 13 * s, style: .mono, align: .center, color: RGBA(1.0, 0.98, 0.22, 1))
        }

        let activePadFamily: InputManager.ControllerFamily = debugControllerFamily ??
            ((input.lastDevice == .controller || input.controllerFamily != .none) ? input.controllerFamily : .none)
        if let sel = (input.morphWheelOpen ? (input.morphWheelSelection ?? engine.player.form) : debugMorphWheelSelection) {
            drawMorphWheel(selection: sel, family: activePadFamily, into: &h, a: a, s: s)
        }
        if input.resetHoldProgress > 0.05 {
            drawResetHoldBar(progress: input.resetHoldProgress, into: &h, W: W, a: a, s: s)
        }
    }

    private func drawStatusBanner(_ text: String, into h: inout SpriteBatch, W: Float, a: CGRect, s: Float) {
        let alpha = Float(min(1.0, engine.statusBannerTimer * 2.2))
        let sz = 13.5 * s
        let maxTextW = Float(a.width) * 0.86
        let lines = wrapText(text, maxWidth: maxTextW, size: sz, style: .body, batch: h)
        let lineH = 19 * s
        let widest = lines.map { h.textWidth($0, size: sz, style: .body) }.max() ?? 160 * s
        let bw = min(Float(a.width) * 0.92, max(280 * s, widest + 44 * s))
        let bh = max(34 * s, Float(lines.count) * lineH + 18 * s)
        let bx = W * 0.5 - bw * 0.5
        let by = Float(a.minY) + 14 * s

        h.rect(x: bx, y: by, w: bw, h: bh, color: RGBA(0.02, 0.03, 0.07, 0.92 * alpha))
        let goldBorder = RGBA(0.85, 0.72, 0.36, 0.75 * alpha)
        h.rect(x: bx, y: by + bh - 1.5, w: bw, h: 1.5, color: goldBorder)
        h.rect(x: bx, y: by, w: bw, h: 1.5, color: goldBorder)
        h.rect(x: bx, y: by, w: 1.5, h: bh, color: goldBorder)
        h.rect(x: bx + bw - 1.5, y: by, w: 1.5, h: bh, color: goldBorder)

        let firstBaseline = by + bh - 12 * s - sz * 0.85
        for (i, line) in lines.enumerated() {
            h.text(line, x: W * 0.5, y: firstBaseline - Float(i) * lineH, size: sz, style: .body, align: .center,
                   color: color(0.98, 0.92, 0.68, alpha))
        }
    }

    /// Plain PAUSED overlay: no menu, the keys are on the strip.
    private func drawPaused(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let a = arenaRect
        h.rect(x: 0, y: Float(a.minY), w: W, h: Float(a.height), color: RGBA(0, 0, 0, 0.60))
        let endLine = "R RESTART ROOM   ·   F11 END GAME (TITLE)"
        let statusLine = "F8: \(controllerSession.statusText(showNoController: false))"
        let bannerText: String
        let bannerColor: RGBA
        let hint: String
        switch controllerSession.pauseBanner {
        case .disconnected:
            bannerText = "CONTROLLER DISCONNECTED"
            bannerColor = color(1.0, 0.38, 0.24)
            hint = "RECONNECT OR PRESS SPACE / F1 FOR KEYS"
        case .reconnected:
            bannerText = "CONTROLLER RECONNECTED"
            bannerColor = color(0.45, 0.96, 0.44)
            hint = "F1, F2, ESC OR OPTIONS TO RESUME"
        case .none:
            bannerText = ""
            bannerColor = color(1, 0.92, 0.78)
            hint = "F2 OR ESC TO RESUME"
        }
        let pw = max(
            h.textWidth("PAUSED", size: 52 * s, style: headStyle, tracking: 8 * s),
            h.textWidth(hint, size: 14 * s, style: bodyStyle, tracking: 1.2 * s),
            h.textWidth(bannerText, size: 18 * s, style: .mono),
            h.textWidth(endLine, size: 14 * s, style: .mono),
            h.textWidth(statusLine, size: 14 * s, style: .mono)
        ) + 84 * s
        let ph: Float = 240 * s
        let py = Float(a.midY) - ph * 0.5
        h.rect(x: W / 2 - pw / 2, y: py, w: pw, h: ph, color: cardBg)
        h.glowText("PAUSED", x: W / 2, y: py + ph - 62 * s, size: 52 * s, style: headStyle,
                   color: color(1, 0.92, 0.78), glowStrength: isMicro ? 0 : 0.45, tracking: 8 * s)
        if !bannerText.isEmpty {
            h.text(bannerText, x: W / 2, y: py + 118 * s, size: 18 * s, style: .mono, align: .center, color: bannerColor)
            h.text(hint, x: W / 2, y: py + 86 * s, size: 14 * s, style: bodyStyle, align: .center, color: color(0.92, 0.96, 1))
        } else {
            h.text(hint, x: W / 2, y: py + 100 * s, size: 14 * s, style: bodyStyle,
                   align: .center, color: color(0.84, 0.86, 0.94), tracking: 1.2 * s)
        }
        h.text(endLine, x: W / 2, y: py + 52 * s, size: 14 * s, style: .mono, align: .center, color: gold)
        h.text(statusLine, x: W / 2, y: py + 24 * s, size: 14 * s, style: .mono, align: .center, color: cyan)
    }

    // MARK: - Title & Pages

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, activePage == .none ? (isMicro ? 0.55 : 0.48) : 1.0))
        if isMicro {
            h.rect(x: 0, y: H - 96 * s, w: W, h: 96 * s, color: black)
            h.rect(x: 0, y: 0, w: W, h: 28 * s, color: black)
        } else {
            drawHiResBands(into: &h, W: W, H: H, s: s, titleMode: true)
        }
        if activePage != .none { return }

        let ly = H * 0.70
        let tagY: Float
        if isMicro {
            let y = BBCTitle.yellow, c = BBCTitle.cyan, w = BBCTitle.white
            let rows = [y, y, y, c, c, c, w, w]
            let width = min(W * 0.56, 540 * s), maxP = 15 * s
            let p = min(maxP, width / 47)
            h.rect(x: W / 2 - 47 * p / 2 - 16 * s, y: ly - 5.5 * p, w: 47 * p + 32 * s, h: 11 * p, color: black)
            BBCTitle.draw("IMOGEN", into: &h, cx: W / 2, cy: ly, width: width, maxPixel: maxP, rows: rows)
            tagY = ly - 5.5 * p - 24 * s
        } else {
            let logoW = min(W * 0.62, 620 * s), logoH = logoW * 240 / 1024
            h.rect(x: W / 2 - logoW * 0.5 - 16 * s, y: ly - logoH * 0.5 - 8 * s, w: logoW + 32 * s, h: logoH + 16 * s, color: cardBg)
            h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.1, h: logoH * 1.3, color: glow(gold, 0.20))
            h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
            tagY = ly - logoH * 0.5 - 24 * s
        }

        let tag = "1986 BBC MICRO CLASSIC  ·  16 PUZZLE CHAMBERS"
        backing(&h, cx: W / 2, y: tagY, w: h.textWidth(tag, size: 15 * s, style: bodyStyle, tracking: 2.5 * s), size: 15 * s, s: s)
        h.text(tag, x: W / 2, y: tagY, size: 15 * s, style: bodyStyle, align: .center,
               color: isMicro ? BBCTitle.yellow : color(0.84, 0.90, 0.98), tracking: 2.5 * s)

        // Showcase all 4 forms
        let castY = H * 0.47
        h.rect(x: W / 2 - 240 * s, y: castY - 48 * s, w: 480 * s, h: 100 * s, color: panelBg)
        let castSprites: [(String, String, Float, Float, Float)] = isMicro
            ? [("bbc_wizard_idle", "WIZARD", -165 * s, 44 * s, 60 * s),
               ("bbc_cat_idle", "CAT", -55 * s, 52 * s, 38 * s),
               ("bbc_monkey_idle", "MONKEY", 55 * s, 44 * s, 46 * s),
               ("bbc_duck_fly0", "DUCK", 165 * s, 44 * s, 42 * s)]
            : [("wizardIdle", "WIZARD", -165 * s, 64 * s, 66 * s),
               ("catIdle", "CAT", -55 * s, 56 * s, 38 * s),
               ("monkeyIdle", "MONKEY", 55 * s, 58 * s, 44 * s),
               ("duckFly0", "DUCK", 165 * s, 54 * s, 50 * s)]
        for (spr, label, dx, sw, sh) in castSprites {
            h.sprite(spr, x: W / 2 + dx, y: castY + 10 * s, w: sw, h: sh)
            h.text(label, x: W / 2 + dx, y: castY - 34 * s, size: 11.5 * s, style: bodyStyle, align: .center,
                   color: isMicro ? BBCTitle.cyan : color(0.84, 0.90, 0.98))
        }

        let blink: Float = Int(time * 2) % 2 == 0 ? 1 : 0.55
        let press = "PRESS SPACE OR F1 TO PLAY"
        let pressY = H * 0.30
        backing(&h, cx: W / 2, y: pressY, w: h.textWidth(press, size: 24 * s, style: headStyle, tracking: 3 * s), size: 24 * s, s: s)
        h.glowText(press, x: W / 2, y: pressY, size: 24 * s, style: headStyle, color: gold * blink,
                   glowStrength: isMicro ? 0 : 0.3, tracking: 3 * s)

        let cleared = engine.progress.data.clearedLevels.count
        let questLine = "QUEST: \(startShuffled ? "SHUFFLED" : "CLASSIC ORDER") (F9)   ·   CLEARED: \(cleared) / 16"
        let questY = H * 0.21
        backing(&h, cx: W / 2, y: questY, w: h.textWidth(questLine, size: 14 * s, style: bodyStyle, tracking: 1.5 * s), size: 14 * s, s: s)
        h.text(questLine, x: W / 2, y: questY, size: 14 * s, style: bodyStyle, align: .center,
               color: cyan, tracking: 1.5 * s)

        let hint = "F5 MANUAL   ·   F6 CONTROLS   ·   F7 CHAMBERS & PASSWORDS"
        let hintY = H * 0.11
        backing(&h, cx: W / 2, y: hintY, w: h.textWidth(hint, size: 14 * s, style: bodyStyle, tracking: 1 * s), size: 14 * s, s: s)
        h.text(hint, x: W / 2, y: hintY, size: 14 * s, style: bodyStyle, align: .center, color: grey, tracking: 1 * s)
    }

    private func drawControlsPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.rect(x: 0, y: 0, w: W, h: H, color: pageBg)
        h.glowText("CONTROLS", x: W / 2, y: H * 0.85, size: 40 * s, style: headStyle, color: gold,
                   glowStrength: isMicro ? 0 : 0.4, tracking: 6 * s)

        let groups: [(String, [(String, String)])] = [
            ("KEYBOARD", [
                ("Move / Climb", "Arrows, WASD, or BBC Z / X"),
                ("Jump / Fly (Duck)", "Space, or Return while moving"),
                ("Pick Up / Use", "E, or Return when standing"),
                ("Drop / Reset Room", "Q or C (Drop)  ·  R (Reset)"),
                ("Shift Form / Hint", "1–4 or Tab  ·  H or F9 (Hint)")
            ]),
            ("CONTROLLER", [
                ("Move / Climb", "Left stick or D-pad"),
                ("Jump / Drop / Use", "A / ✕ (Jump) · B / ○ (Drop) · X / □ (Use)"),
                ("Morph Wheel", "Hold L1/R1 (LB/RB) + Stick -> Release"),
                ("Quick Morph", "L2 (LT) + Face Buttons"),
                ("Mode / Reset / Pause", "Options/View (Hold Reset) · Menu (Pause)")
            ])
        ]

        var y = H * 0.74
        for (heading, rows) in groups {
            h.text(heading, x: W / 2, y: y, size: 17 * s, style: headStyle, align: .center, color: cyan, tracking: 3 * s)
            y -= 30 * s
            for r in rows {
                h.text(r.0.uppercased(), x: W / 2 - 24 * s, y: y, size: 13.5 * s, style: bodyStyle, align: .right,
                       color: color(0.62, 0.72, 0.84), tracking: 1.5 * s)
                h.text(r.1, x: W / 2, y: y, size: 15.5 * s, style: bodyStyle, color: color(0.92, 0.96, 1))
                y -= 28 * s
            }
            y -= 20 * s
        }

        h.text("F8 CHOOSES KEYS OR JOYSTICK   ·   NOW: \(controllerSession.statusText(showNoController: true))", x: W / 2, y: H * 0.14,
               size: 15 * s, style: bodyStyle, align: .center, color: gold, tracking: 1.5 * s)
        let foot = isTitle ? "ESC TO CLOSE   ·   SPACE TO PLAY" : "ESC TO CLOSE"
        h.text(foot, x: W / 2, y: H * 0.08, size: 14 * s, style: bodyStyle, align: .center, color: grey, tracking: 1 * s)
    }

    private func drawChambersPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.rect(x: 0, y: 0, w: W, h: H, color: pageBg)

        let titleCol = isMicro ? RGBA(1.0, 0.98, 0.22, 1) : gold
        let cyanCol = RGBA(0.44, 0.92, 1.0, 1)
        let greenCol = RGBA(0.34, 0.96, 0.48, 1)
        let textCol = RGBA(0.95, 0.96, 0.98, 1)
        let dimCol = RGBA(0.66, 0.72, 0.82, 1)

        h.glowText("CHAMBERS & PASSWORDS", x: W * 0.5, y: H * 0.89, size: 32 * s,
                   style: headStyle, color: titleCol, glowStrength: isMicro ? 0 : 0.35, tracking: 4 * s)

        let curEntry = ImogenEngine.passwordEntry(forLevel: engine.currentLevelDef.number)
        let clearedCount = engine.progress.data.clearedLevels.count
        h.text("CURRENT: \(curEntry.code) - \(engine.currentLevelDef.title)   ·   CHANGES: \(engine.changesRemaining)   ·   CLEARED: \(clearedCount)/16",
               x: W * 0.5, y: H * 0.835, size: 13 * s, style: .mono, align: .center, color: cyanCol)

        let hintLines = wrapText("HINT: \(engine.currentLevelDef.hint)", maxWidth: W - 120 * s, size: 13 * s, style: bodyStyle, batch: h).prefix(2)
        for (i, line) in hintLines.enumerated() {
            h.text(line, x: W * 0.5, y: H * 0.79 - Float(i) * 18 * s,
                   size: 13 * s, style: bodyStyle, align: .center, color: greenCol)
        }

        // Password input box
        let pw = min(W - 80 * s, 760 * s)
        let px = (W - pw) * 0.5
        let boxY = H * 0.675, boxH: Float = 36 * s
        h.rect(x: px, y: boxY, w: pw, h: boxH, color: isMicro ? RGBA(0.08, 0.12, 0.14, 1) : RGBA(0.06, 0.09, 0.16, 1))
        let blink = Int(time * 2.5) % 2 == 0 ? "_" : " "
        let shown = passwordText.isEmpty ? "TYPE CODE (A-P) OR USE ARROWS\(blink)" : (passwordText + blink)
        h.text(shown, x: px + 16 * s, y: boxY + 11 * s, size: 15 * s, style: .mono, align: .left,
               color: passwordText.isEmpty ? RGBA(0.55, 0.62, 0.72, 1) : titleCol)

        if !passwordError.isEmpty {
            h.text(passwordError, x: W * 0.5, y: boxY - 20 * s, size: 12 * s, style: .mono, align: .center,
                   color: RGBA(1.0, 0.42, 0.32, 1))
        }

        // 2-column chamber directory (status + click/arrow warp)
        passwordRowRects = []
        let listTop = H * 0.585
        let colW = (pw - 16 * s) * 0.5
        for (i, entry) in ImogenEngine.bbcPasswords.enumerated() {
            let col = i / 8
            let row = i % 8
            let rx = px + Float(col) * (colW + 16 * s)
            let ry = listTop - Float(row) * 32 * s
            let r = CGRect(x: CGFloat(rx), y: CGFloat(ry - 6 * s), width: CGFloat(colW), height: CGFloat(26 * s))
            passwordRowRects.append(r)

            let hovered = input.mousePoint.map { r.contains($0) } ?? false
            let selected = (i == passwordListIndex) || hovered
            if selected {
                h.rect(x: rx, y: ry - 6 * s, w: colW, h: 26 * s,
                       color: isMicro ? RGBA(0.04, 0.18, 0.24, 1.0) : RGBA(0.10, 0.22, 0.36, 0.92))
            }
            let isDone = engine.progress.data.clearedLevels.contains(entry.levelNumber)
            let isHere = (entry.levelNumber == engine.currentLevelDef.number)
            let mark = isDone ? "[DONE]" : (isHere ? "[HERE]" : "[    ]")
            let rowCol = selected ? titleCol : (isDone ? greenCol : (isHere ? cyanCol : dimCol))
            h.text("\(mark) \(entry.code) - \(entry.password)", x: rx + 10 * s, y: ry + 1 * s,
                   size: 13 * s, style: .mono, align: .left, color: selected ? titleCol : (rowCol == dimCol ? textCol : rowCol))
        }

        let savedText = engine.progress.hasSavedCheckpoint ? "CHECKPOINT SAVED (CMD+L LOAD · CMD+S SAVE)" : "CMD+S TO SAVE CHECKPOINT"
        h.text(savedText, x: W * 0.5, y: H * 0.175, size: 12.5 * s, style: .mono, align: .center, color: cyanCol)

        // Action buttons
        let btnW: Float = 160 * s, btnH: Float = 32 * s, btnY = H * 0.085
        passwordConfirmRect = CGRect(x: CGFloat(W * 0.5 - btnW - 14 * s), y: CGFloat(btnY), width: CGFloat(btnW), height: CGFloat(btnH))
        passwordCancelRect = CGRect(x: CGFloat(W * 0.5 + 14 * s), y: CGFloat(btnY), width: CGFloat(btnW), height: CGFloat(btnH))
        for (label, r, accent) in [("WARP (RETURN)", passwordConfirmRect, true), ("CLOSE (ESC)", passwordCancelRect, false)] {
            let hov = input.mousePoint.map { r.contains($0) } ?? false
            h.rect(x: Float(r.minX), y: Float(r.minY), w: Float(r.width), h: Float(r.height),
                   color: hov ? RGBA(0.24, 0.50, 0.72, 0.95) : (accent ? RGBA(0.12, 0.28, 0.44, 0.92) : RGBA(0.08, 0.11, 0.17, 0.90)))
            h.text(label, x: Float(r.midX), y: Float(r.midY) - 6 * s, size: 12.5 * s, style: bodyStyle, align: .center,
                   color: titleCol)
        }
    }

    private func drawInstructions(into h: inout SpriteBatch, W: Float, H: Float) {
        let pages = InstructionsBook.pages
        let idx = max(0, min(pages.count - 1, instructionsPage))
        let page = pages[idx]
        let s = H / 768

        h.rect(x: 0, y: 0, w: W, h: H, color: pageBg)

        let pw = min(W - 48 * s, 880 * s)
        let ph = min(H - 36 * s, 680 * s)
        let px = (W - pw) * 0.5
        let py = (H - ph) * 0.5
        instrPanelRect = CGRect(x: CGFloat(px), y: CGFloat(py), width: CGFloat(pw), height: CGFloat(ph))

        if isMicro {
            // Authentic 1986 BBC Micro MODE 7 Teletext manual frame
            h.rect(x: px, y: py, w: pw, h: ph, color: black)
            let bCyan = RGBA(0.35, 0.96, 1.0, 1)
            let bYellow = RGBA(1.0, 0.98, 0.22, 1)
            let bGreen = RGBA(0.28, 1.0, 0.42, 1)
            let bWhite = RGBA(1.0, 1.0, 1.0, 1)

            h.rect(x: px, y: py + ph - 3, w: pw, h: 3, color: bCyan)
            h.rect(x: px, y: py, w: pw, h: 3, color: bCyan)
            h.rect(x: px, y: py, w: 3, h: ph, color: bCyan)
            h.rect(x: px + pw - 3, y: py, w: 3, h: ph, color: bCyan)

            h.text("IMOGEN", x: px + 26 * s, y: py + ph - 42 * s, size: 22 * s, style: .mono, align: .left, color: bYellow)
            h.text(page.title, x: px + pw * 0.5, y: py + ph - 42 * s, size: 17 * s, style: .mono, align: .center, color: bCyan)
            h.text("PAGE \(idx + 1)/\(pages.count)", x: px + pw - 26 * s, y: py + ph - 42 * s, size: 15 * s, style: .mono, align: .right, color: bYellow)

            h.rect(x: px + 20 * s, y: py + ph - 62 * s, w: pw - 40 * s, h: 2, color: RGBA(0.35, 0.96, 1.0, 0.55))

            var cursorY = py + ph - 94 * s
            for line in page.lines {
                if line.role == .spacer {
                    cursorY -= 12 * s
                    continue
                }
                let col: RGBA = switch line.role {
                case .heading:    bCyan
                case .subheading: bYellow
                case .accent:     bGreen
                case .body, .mono: bWhite
                case .spacer:     bWhite
                }
                h.text(line.text, x: px + 28 * s, y: cursorY, size: 14 * s, style: .mono, align: .left, color: col)
                cursorY -= 24 * s
            }

            let footerY = py + 58 * s
            h.rect(x: px + 20 * s, y: footerY + 24 * s, w: pw - 40 * s, h: 2, color: RGBA(0.35, 0.96, 1.0, 0.55))
            let flash = Float(0.55 + 0.45 * sin(time * 5.0))
            h.text("Press <SPACE BAR> to continue · <LEFT/RIGHT> page · <P> passwords · <ESC> close",
                   x: px + pw * 0.5, y: py + 62 * s, size: 12 * s, style: .mono, align: .center,
                   color: RGBA(1.0 * flash + 0.2, 0.98 * flash + 0.2, 0.22, 1))
        } else {
            // Hi-Res Arcane Grimoire frame
            h.rect(x: px, y: py, w: pw, h: ph, color: RGBA(0.025, 0.035, 0.075, 0.98))
            let borderGold = RGBA(0.85, 0.72, 0.36, 0.72)
            h.rect(x: px, y: py + ph - 2, w: pw, h: 2, color: borderGold)
            h.rect(x: px, y: py, w: pw, h: 2, color: borderGold)
            h.rect(x: px, y: py, w: 2, h: ph, color: borderGold)
            h.rect(x: px + pw - 2, y: py, w: 2, h: ph, color: borderGold)

            let bodyCol = color(0.92, 0.94, 0.98)

            h.glowText(page.title, x: px + 34 * s, y: py + ph - 46 * s, size: 24 * s, style: .display, align: .left, color: gold, glowStrength: 0.35, tracking: 2 * s)
            h.text(page.subtitle, x: px + 34 * s, y: py + ph - 68 * s, size: 11.5 * s, style: .body, align: .left, color: cyan * 0.85, tracking: 1.8 * s)
            h.text("PAGE \(idx + 1) / \(pages.count)", x: px + pw - 34 * s, y: py + ph - 48 * s, size: 14 * s, style: .body, align: .right, color: gold, tracking: 1.5 * s)
            h.rect(x: px + 30 * s, y: py + ph - 82 * s, w: pw - 60 * s, h: 1.5, color: RGBA(0.42, 0.84, 1.0, 0.32))

            var cursorY = py + ph - 114 * s
            for line in page.lines {
                if line.role == .spacer {
                    cursorY -= 12 * s
                    continue
                }
                let st: FontStyle = (line.role == .mono) ? .mono : .body
                let sz: Float = (line.role == .mono) ? 13.5 * s : (line.role == .heading ? 17 * s : 15 * s)
                let col: RGBA = switch line.role {
                case .heading:    gold
                case .subheading: cyan
                case .accent:     color(0.98, 0.86, 0.56)
                case .body:       bodyCol
                case .mono:       color(0.88, 0.94, 1.0)
                case .spacer:     bodyCol
                }
                h.text(line.text, x: px + 36 * s, y: cursorY, size: sz, style: st, align: .left, color: col)
                cursorY -= (line.role == .mono ? 23.5 * s : (line.role == .heading ? 26 * s : 24 * s))
            }

            h.rect(x: px + 30 * s, y: py + 74 * s, w: pw - 60 * s, h: 1.5, color: RGBA(0.42, 0.84, 1.0, 0.25))
            h.text("LEFT/RIGHT or SPACE: Page   ·   P: Passwords   ·   F12: BBC Mode 7   ·   ESC: Close",
                   x: px + pw * 0.5, y: py + 56 * s, size: 11 * s, style: .mono, align: .center, color: color(0.68, 0.76, 0.88))
        }

        // Interactive footer buttons shared across Hi-Res & BBC Mode 7
        let btnW: Float = 128 * s, btnH: Float = 30 * s
        let btnY = py + 18 * s
        let btnFont: FontStyle = isMicro ? .mono : .body
        let prevX = px + 36 * s
        let nextX = px + 36 * s + btnW + 16 * s
        let closeX = px + pw - 36 * s - btnW

        instrPrevRect = CGRect(x: CGFloat(prevX), y: CGFloat(btnY), width: CGFloat(btnW), height: CGFloat(btnH))
        instrNextRect = CGRect(x: CGFloat(nextX), y: CGFloat(btnY), width: CGFloat(btnW), height: CGFloat(btnH))
        instrCloseRect = CGRect(x: CGFloat(closeX), y: CGFloat(btnY), width: CGFloat(btnW), height: CGFloat(btnH))

        let btns: [(String, CGRect)] = [
            ("← PREV", instrPrevRect),
            ("NEXT →", instrNextRect),
            ("CLOSE (ESC)", instrCloseRect)
        ]
        for (title, r) in btns {
            let hovered = input.mousePoint.map { r.contains($0) } ?? false
            let bg: RGBA = if isMicro {
                hovered ? RGBA(0.35, 0.96, 1.0, 0.30) : RGBA(0.10, 0.14, 0.18, 0.90)
            } else {
                hovered ? RGBA(0.18, 0.42, 0.62, 0.95) : RGBA(0.06, 0.10, 0.18, 0.90)
            }
            let fg: RGBA = isMicro
                ? (hovered ? RGBA(1, 1, 1, 1) : RGBA(1.0, 0.98, 0.22, 1))
                : (hovered ? color(1, 1, 1) : color(0.84, 0.90, 0.98))
            h.rect(x: Float(r.minX), y: Float(r.minY), w: Float(r.width), h: Float(r.height), color: bg)
            h.text(title, x: Float(r.midX), y: Float(r.midY) - 6 * s, size: 12.5 * s, style: btnFont, align: .center, color: fg)
        }
    }

    private func drawVictory(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.72))
        h.glowText("SANCTUARY RECLAIMED", x: W * 0.5, y: H * 0.64, size: 46 * s, style: headStyle, color: gold,
                   glowStrength: isMicro ? 0 : 0.5)
        h.text("ALL 16 SPELL FRAGMENTS RESTORED · \(engine.changesRemaining) TRANSFORMATIONS REMAINING",
               x: W * 0.5, y: H * 0.52, size: 17 * s, style: bodyStyle, align: .center, color: cyan)
        h.text("PRESS SPACE OR F11 FOR THE TITLE PAGE", x: W * 0.5, y: H * 0.38, size: 16 * s, style: bodyStyle,
               align: .center, color: color(0.95, 0.96, 0.98))
    }
}
