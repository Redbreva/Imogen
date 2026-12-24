import AppKit
import BBCController
import CoreHaptics
import GameController
import ImogenCore

/// How the player plays besides the keyboard, chosen with F8: keyboard only (the default), or a joystick /
/// game controller as well. The keyboard always works.
typealias ControlMode = BBCControlMode

final class InputManager {
    enum Device { case keyboard, mouse, controller }

    enum ControllerFamily: Equatable {
        case none, playstation, xbox, generic

        var label: String {
            switch self {
            case .none:        return "KEYBOARD"
            case .playstation: return "PS5 / DUALSHOCK"
            case .xbox:        return "XBOX WIRELESS"
            case .generic:     return "GAMEPAD"
            }
        }
    }

    struct MenuNav {
        var up = false
        var down = false
        var left = false
        var right = false
        var confirm = false
        var back = false
        var pause = false
    }

    struct SceneActions {
        var toggleHint = false
        var cycleDisplay = false
    }

    private(set) var lastDevice: Device = .keyboard
    private(set) var controllerFamily: ControllerFamily = .none
    private(set) var controllerEnabled = false
    private(set) var mousePoint: CGPoint?
    private(set) var mouseDown = false
    private var pendingClick: CGPoint?

    // Expose live controller Morph Wheel & Reset Hold HUD state
    private(set) var morphWheelOpen: Bool = false
    private(set) var morphWheelSelection: ImogenForm?
    private(set) var resetHoldProgress: Float = 0

    private var downKeys: Set<UInt16> = []
    private var pressedKeys: Set<UInt16> = []
    private var gameplayPressedKeys: Set<UInt16> = []
    private var typedCharacters: String = ""
    private var menuNav = MenuNav()
    private var actions = SceneActions()

    private var prevPadPause = false
    private var prevPadJump = false
    private var prevPadUse = false
    private var prevPadDrop = false
    private var prevPadHint = false
    private var prevPadConfirm = false
    private var prevPadBack = false
    private var prevPadWheel = false
    private var prevPadChordMask: Int = 0

    private var prevMenuUp = false
    private var prevMenuDown = false
    private var prevMenuLeft = false
    private var prevMenuRight = false
    private var menuRepeatTimer: Double = 0

    private var optionsHoldTime: Double = 0
    private var optionsWasDown = false
    private var resetFiredDuringHold = false

    let controllerMonitor = BBCControllerMonitor()
    var hasController: Bool { controllerMonitor.hasController }
    var controllerBattery: BBCControllerBattery? { controllerMonitor.battery }
    private weak var controller: GCController?
    private var hapticEngine: CHHapticEngine?

    enum K {
        static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
        static let a: UInt16 = 0, s: UInt16 = 1, d: UInt16 = 2, f: UInt16 = 3, h: UInt16 = 4
        static let z: UInt16 = 6, x: UInt16 = 7, c: UInt16 = 8, q: UInt16 = 12, w: UInt16 = 13, e: UInt16 = 14, r: UInt16 = 15
        static let num1: UInt16 = 18, num2: UInt16 = 19, num3: UInt16 = 20, num4: UInt16 = 21
        static let m: UInt16 = 46, p: UInt16 = 35, g: UInt16 = 5, i: UInt16 = 34
        static let leftBracket: UInt16 = 33, rightBracket: UInt16 = 30, slash: UInt16 = 44, deleteKey: UInt16 = 51
        static let space: UInt16 = 49, enter: UInt16 = 36, ret: UInt16 = 76, tab: UInt16 = 48, esc: UInt16 = 53
    }

    init() {
        GCController.shouldMonitorBackgroundEvents = false
        NotificationCenter.default.addObserver(self, selector: #selector(padConnected), name: .GCControllerDidConnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(padDisconnected), name: .GCControllerDidDisconnect, object: nil)
        if let pad = GCController.controllers().first { connectController(pad) }
    }

    @objc private func padConnected(_ note: Notification) {
        controllerMonitor.refreshController()
        if let pad = controllerMonitor.controller ?? (note.object as? GCController) {
            connectController(pad)
        }
    }

    @objc private func padDisconnected(_ note: Notification) {
        controllerMonitor.refreshController()
        if controller === note.object as? GCController || controllerMonitor.controller == nil {
            controller = nil
            controllerFamily = .none
            morphWheelOpen = false
            morphWheelSelection = nil
            hapticEngine?.stop()
            hapticEngine = nil
            if let fallback = controllerMonitor.controller {
                connectController(fallback)
            }
        }
    }

    private func detectFamily(_ pad: GCController) -> ControllerFamily {
        let profile = pad.physicalInputProfile
        if profile is GCDualSenseGamepad || profile is GCDualShockGamepad {
            return .playstation
        }
        if profile is GCXboxGamepad {
            return .xbox
        }
        let info = ((pad.vendorName ?? "") + " " + pad.productCategory).lowercased()
        if info.contains("sony") || info.contains("dualsense") || info.contains("dualshock") || info.contains("playstation") {
            return .playstation
        }
        if info.contains("xbox") || info.contains("microsoft") {
            return .xbox
        }
        return .generic
    }

    private func connectController(_ pad: GCController) {
        controller = pad
        controllerFamily = detectFamily(pad)
        if controllerEnabled { lastDevice = .controller }
        if let h = pad.haptics, let eng = h.createEngine(withLocality: .default) {
            hapticEngine = eng
            try? eng.start()
        }
    }

    /// Switches the controller on or off (F8); the keyboard always works.
    func setDevices(controller enable: Bool) {
        guard enable != controllerEnabled else { return }
        controllerEnabled = enable
        clearAll()
        if !enable {
            morphWheelOpen = false
            morphWheelSelection = nil
            resetHoldProgress = 0
            lastDevice = .keyboard
        } else if controller != nil {
            lastDevice = .controller
        }
    }

    private func refreshActiveController() {
        controllerMonitor.refreshController()
        let active = controllerMonitor.controller
        if active !== controller {
            if let active {
                connectController(active)
            } else {
                controller = nil
                controllerFamily = .none
                morphWheelOpen = false
                morphWheelSelection = nil
                hapticEngine?.stop()
                hapticEngine = nil
            }
        } else if let c = active {
            controllerFamily = detectFamily(c)
        }
    }

    /// Space, Return or A has just started the game, and must be let go before it does anything in it.
    func dropStartKeys() {
        startKeys = [K.space, K.enter, K.ret]
        prevPadJump = true
        startHeld = true
    }

    private var startKeys: Set<UInt16> = []
    private var startHeld = false
    private func padA(_ isPressed: Bool) -> Bool {
        if !isPressed { startHeld = false }
        return isPressed && !startHeld
    }

    func keyDown(_ code: UInt16, characters: String?, isPlaying: Bool, isRepeat: Bool = false) {
        if isRepeat, startKeys.contains(code) { return }
        startKeys.remove(code)
        lastDevice = .keyboard
        downKeys.insert(code)
        pressedKeys.insert(code)
        if isPlaying {
            gameplayPressedKeys.insert(code)
        }
        if let chars = characters {
            typedCharacters.append(chars)
        }

        if !isPlaying {
            if code == K.up || code == K.w { menuNav.up = true }
            if code == K.down || code == K.s { menuNav.down = true }
            if code == K.left || code == K.a { menuNav.left = true }
            if code == K.right || code == K.d { menuNav.right = true }
            if code == K.enter || code == K.ret || code == K.space { menuNav.confirm = true }
            if code == K.esc { menuNav.back = true }
        }
        if code == K.p || code == K.esc { menuNav.pause = true }
    }

    func keyUp(_ code: UInt16) {
        downKeys.remove(code)
    }

    func flagsChanged(_ flags: NSEvent.ModifierFlags) { _ = flags }

    func mouseMoved(to p: CGPoint, delta: Double) {
        if delta > 0.2 { lastDevice = .mouse }
        mousePoint = p
    }

    func mouseButton(_ button: Int, down: Bool) {
        if button == 0 {
            lastDevice = .mouse
            if down && !mouseDown { pendingClick = mousePoint }
            mouseDown = down
        }
    }

    func consumeClick() -> CGPoint? {
        let out = pendingClick
        pendingClick = nil
        return out
    }

    func clearAll() {
        downKeys.removeAll()
        pressedKeys.removeAll()
        gameplayPressedKeys.removeAll()
        typedCharacters = ""
        menuNav = MenuNav()
        actions = SceneActions()
        mouseDown = false
        pendingClick = nil
        morphWheelOpen = false
        morphWheelSelection = nil
        resetHoldProgress = 0
        optionsHoldTime = 0
        optionsWasDown = false
    }

    func clearGameplayEdges() {
        gameplayPressedKeys.removeAll()
    }

    func consumeTypedCharacters() -> String {
        let out = typedCharacters
        typedCharacters = ""
        return out
    }

    func wasPressed(_ code: UInt16) -> Bool { pressedKeys.contains(code) }

    func consumeSceneActions() -> SceneActions {
        let out = actions
        actions = SceneActions()
        return out
    }

    func menu(dt: Double = 1.0 / 60.0) -> MenuNav {
        refreshActiveController()
        var nav = menuNav
        if controllerEnabled, let pad = controllerMonitor.extendedGamepad {
            let stickY = pad.leftThumbstick.yAxis.value
            let stickX = pad.leftThumbstick.xAxis.value
            let upNow = pad.dpad.up.isPressed || stickY > 0.55
            let downNow = pad.dpad.down.isPressed || stickY < -0.55
            let leftNow = pad.dpad.left.isPressed || stickX < -0.55
            let rightNow = pad.dpad.right.isPressed || stickX > 0.55

            let anyDir = upNow || downNow || leftNow || rightNow
            if anyDir { lastDevice = .controller }
            var repeatPulse = false
            if anyDir {
                menuRepeatTimer += dt
                if menuRepeatTimer >= 0.36 {
                    repeatPulse = true
                    menuRepeatTimer -= 0.14
                }
            } else {
                menuRepeatTimer = 0
            }

            if upNow && (!prevMenuUp || repeatPulse) { nav.up = true }
            if downNow && (!prevMenuDown || repeatPulse) { nav.down = true }
            if leftNow && (!prevMenuLeft || repeatPulse) { nav.left = true }
            if rightNow && (!prevMenuRight || repeatPulse) { nav.right = true }
            prevMenuUp = upNow; prevMenuDown = downNow; prevMenuLeft = leftNow; prevMenuRight = rightNow

            let confNow = pad.buttonA.isPressed
            if confNow && !prevPadConfirm { nav.confirm = true; lastDevice = .controller }
            prevPadConfirm = confNow

            let backNow = pad.buttonB.isPressed
            if backNow && !prevPadBack { nav.back = true; lastDevice = .controller }
            prevPadBack = backNow
        }
        return nav
    }

    func gameplayInput(dt: Double = 1.0 / 60.0, currentForm: ImogenForm, availableForms: [ImogenForm]) -> InputState {
        refreshActiveController()
        var s = InputState()
        // Keyboard: modern Arrows/WASD + classic BBC Micro Z (left) / X (right) / Return (jump when moving, use when still)
        s.left = downKeys.contains(K.left) || downKeys.contains(K.a) || downKeys.contains(K.z)
        s.right = downKeys.contains(K.right) || downKeys.contains(K.d) || downKeys.contains(K.x)
        s.up = downKeys.contains(K.up) || downKeys.contains(K.w)
        s.down = downKeys.contains(K.down) || downKeys.contains(K.s)

        let movingHoriz = s.left || s.right
        let bbcReturnJustPressed = gameplayPressedKeys.contains(K.enter) || gameplayPressedKeys.contains(K.ret)
        let bbcReturnHeld = downKeys.contains(K.enter) || downKeys.contains(K.ret)

        s.jumpPressed = gameplayPressedKeys.contains(K.space) || (bbcReturnJustPressed && movingHoriz)
        s.jumpHeld = downKeys.contains(K.space) || (bbcReturnHeld && movingHoriz)
        s.usePressed = gameplayPressedKeys.contains(K.e) || (bbcReturnJustPressed && !movingHoriz)
        s.dropPressed = gameplayPressedKeys.contains(K.q) || gameplayPressedKeys.contains(K.c)
        s.restartPressed = gameplayPressedKeys.contains(K.r)
        s.cycleForm = gameplayPressedKeys.contains(K.tab)

        if gameplayPressedKeys.contains(K.num1) { s.morphTo = .wizard }
        else if gameplayPressedKeys.contains(K.num2) { s.morphTo = .cat }
        else if gameplayPressedKeys.contains(K.num3) { s.morphTo = .monkey }
        else if gameplayPressedKeys.contains(K.num4) { s.morphTo = .duck }

        if controllerEnabled, let pad = controllerMonitor.extendedGamepad {
            let lx = pad.leftThumbstick.xAxis.value
            let ly = pad.leftThumbstick.yAxis.value
            let rx = pad.rightThumbstick.xAxis.value
            let ry = pad.rightThumbstick.yAxis.value

            let dpadX: Float = pad.dpad.left.isPressed ? -1 : (pad.dpad.right.isPressed ? 1 : 0)
            let dpadY: Float = pad.dpad.up.isPressed ? 1 : (pad.dpad.down.isPressed ? -1 : 0)

            let activePadInput = abs(lx) > 0.25 || abs(ly) > 0.25 || abs(rx) > 0.25 || abs(ry) > 0.25 ||
                dpadX != 0 || dpadY != 0 || pad.leftShoulder.isPressed || pad.rightShoulder.isPressed ||
                pad.leftTrigger.value > 0.25 || pad.buttonA.isPressed || pad.buttonB.isPressed ||
                pad.buttonX.isPressed || pad.buttonY.isPressed
            if activePadInput { lastDevice = .controller }

            // Method 1: Zero-Waste Arcane Morph Wheel (Hold L1/LB or R1/RB)
            let wheelHeld = pad.leftShoulder.isPressed || pad.rightShoulder.isPressed
            let chordHeld = pad.leftTrigger.value > 0.45

            if wheelHeld {
                if !prevPadWheel {
                    morphWheelSelection = currentForm
                }
                morphWheelOpen = true
                // Accept Right Stick, Left Stick, or D-Pad to aim wheel slice without moving character
                let aimX = abs(rx) > 0.32 ? rx : (dpadX != 0 ? dpadX : lx)
                let aimY = abs(ry) > 0.32 ? ry : (dpadY != 0 ? dpadY : ly)
                if let picked = MorphWheelHelper.directionSelection(x: aimX, y: aimY) {
                    if picked != morphWheelSelection {
                        morphWheelSelection = picked
                        rumble(intensity: 0.24, sharpness: 0.85, duration: 0.05)
                    }
                }
            } else {
                if prevPadWheel {
                    if let target = MorphWheelHelper.commitOnRelease(
                        selection: morphWheelSelection,
                        currentForm: currentForm,
                        availableForms: availableForms
                    ) {
                        s.morphTo = target
                    }
                    morphWheelSelection = nil
                }
                morphWheelOpen = false

                // Normal movement & platforming only when wheel is closed so players never slip off ledges
                if pad.dpad.left.isPressed || lx < -0.35 { s.left = true }
                if pad.dpad.right.isPressed || lx > 0.35 { s.right = true }
                if pad.dpad.up.isPressed || ly > 0.42 { s.up = true }
                if pad.dpad.down.isPressed || ly < -0.42 { s.down = true }
            }
            prevPadWheel = wheelHeld

            if chordHeld && !wheelHeld {
                // Method 2: Instant direct chord (Hold L2/LT + Triangle/Y=Wizard, Circle/B=Cat, Square/X=Monkey, Cross/A=Duck)
                let mask = (pad.buttonY.isPressed ? 1 : 0) | (pad.buttonB.isPressed ? 2 : 0) |
                           (pad.buttonX.isPressed ? 4 : 0) | (pad.buttonA.isPressed ? 8 : 0)
                let newlyPressed = mask & ~prevPadChordMask
                if (newlyPressed & 1) != 0 { s.morphTo = .wizard }
                else if (newlyPressed & 2) != 0 { s.morphTo = .cat }
                else if (newlyPressed & 4) != 0 { s.morphTo = .monkey }
                else if (newlyPressed & 8) != 0 { s.morphTo = .duck }
                prevPadChordMask = mask
                prevPadJump = pad.buttonA.isPressed
                prevPadUse = pad.buttonX.isPressed
                prevPadDrop = pad.buttonB.isPressed
                prevPadHint = pad.buttonY.isPressed
            } else {
                prevPadChordMask = 0
                if !wheelHeld {
                    let jumpNow = padA(pad.buttonA.isPressed)
                    if jumpNow && !prevPadJump { s.jumpPressed = true }
                    if jumpNow { s.jumpHeld = true }
                    prevPadJump = jumpNow

                    let useNow = pad.buttonX.isPressed
                    if useNow && !prevPadUse { s.usePressed = true }
                    prevPadUse = useNow

                    let dropNow = pad.buttonB.isPressed
                    if dropNow && !prevPadDrop { s.dropPressed = true }
                    prevPadDrop = dropNow

                    let hintNow = pad.buttonY.isPressed
                    if hintNow && !prevPadHint { actions.toggleHint = true }
                    prevPadHint = hintNow
                }
            }

            // Create / Share (PS) or View (Xbox): Tap = Cycle Display Mode, Hold >= 0.7s = Reset Room safely
            if let opts = pad.buttonOptions {
                if opts.isPressed {
                    lastDevice = .controller
                    optionsWasDown = true
                    optionsHoldTime += dt
                    resetHoldProgress = Float(min(1.0, optionsHoldTime / 0.70))
                    if optionsHoldTime >= 0.70 && !resetFiredDuringHold {
                        resetFiredDuringHold = true
                        s.restartPressed = true
                        rumble(intensity: 0.55, sharpness: 0.60, duration: 0.14)
                    }
                } else {
                    if optionsWasDown && !resetFiredDuringHold && optionsHoldTime < 0.65 {
                        actions.cycleDisplay = true
                    }
                    optionsWasDown = false
                    optionsHoldTime = 0
                    resetFiredDuringHold = false
                    resetHoldProgress = 0
                }
            }
        } else {
            morphWheelOpen = false
            morphWheelSelection = nil
            resetHoldProgress = 0
        }

        gameplayPressedKeys.removeAll()
        return s
    }

    func consumeControllerPauseEdge() -> Bool {
        guard controllerEnabled, let pad = controllerMonitor.extendedGamepad else { prevPadPause = false; return false }
        let now = pad.buttonMenu.isPressed
        let edge = now && !prevPadPause
        prevPadPause = now
        if edge { lastDevice = .controller }
        return edge
    }

    func endFrame() {
        pressedKeys.removeAll()
        typedCharacters = ""
        menuNav = MenuNav()
        pendingClick = nil
    }

    func rumble(intensity: Float, sharpness: Float, duration: Double) {
        guard controllerEnabled, let hapticEngine else { return }
        let i = CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity)
        let s = CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
        let ev = CHHapticEvent(eventType: .hapticTransient, parameters: [i, s], relativeTime: 0, duration: duration)
        if let pat = try? CHHapticPattern(events: [ev], parameters: []),
           let player = try? hapticEngine.makePlayer(with: pat) {
            try? player.start(atTime: 0)
        }
    }

    func updateLightBar(form: ImogenForm, spellCollected: Bool) {
        guard controllerEnabled, let light = controllerMonitor.controller?.light else { return }
        if spellCollected {
            light.color = GCColor(red: 0.35, green: 0.92, blue: 1.0)
        } else {
            switch form {
            case .wizard: light.color = GCColor(red: 0.42, green: 0.56, blue: 0.95)
            case .cat:    light.color = GCColor(red: 0.95, green: 0.72, blue: 0.25)
            case .monkey: light.color = GCColor(red: 0.85, green: 0.52, blue: 0.24)
            case .duck:   light.color = GCColor(red: 0.22, green: 0.85, blue: 0.55)
            }
        }
    }
}
