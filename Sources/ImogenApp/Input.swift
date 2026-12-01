import AppKit
import CoreHaptics
import GameController
import ImogenCore

final class InputManager {
    enum Device { case keyboard, mouse, controller }

    struct MenuNav {
        var up = false
        var down = false
        var left = false
        var right = false
        var confirm = false
        var back = false
        var pause = false
    }

    private(set) var lastDevice: Device = .keyboard
    private(set) var mousePoint: CGPoint?
    private(set) var mouseDown = false

    private var downKeys: Set<UInt16> = []
    private var pressedKeys: Set<UInt16> = []
    private var menuNav = MenuNav()
    private var prevPadPause = false
    private var prevPadJump = false
    private var prevPadUse = false
    private var prevPadCycle = false
    private var padMorphPressed: ImogenForm?

    private weak var controller: GCController?
    private var hapticEngine: CHHapticEngine?

    enum K {
        static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
        static let a: UInt16 = 0, s: UInt16 = 1, d: UInt16 = 2, f: UInt16 = 3, h: UInt16 = 4
        static let z: UInt16 = 6, x: UInt16 = 7, c: UInt16 = 8, q: UInt16 = 12, w: UInt16 = 13, e: UInt16 = 14, r: UInt16 = 15
        static let num1: UInt16 = 18, num2: UInt16 = 19, num3: UInt16 = 20, num4: UInt16 = 21
        static let m: UInt16 = 46, p: UInt16 = 35, g: UInt16 = 5
        static let space: UInt16 = 49, enter: UInt16 = 36, ret: UInt16 = 76, tab: UInt16 = 48, esc: UInt16 = 53
    }

    init() {
        NotificationCenter.default.addObserver(self, selector: #selector(padConnected), name: .GCControllerDidConnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(padDisconnected), name: .GCControllerDidDisconnect, object: nil)
        if let pad = GCController.controllers().first { connectController(pad) }
    }

    @objc private func padConnected(_ note: Notification) {
        if let pad = note.object as? GCController { connectController(pad) }
    }

    @objc private func padDisconnected(_ note: Notification) {
        if controller === note.object as? GCController {
            controller = nil
            hapticEngine?.stop()
            hapticEngine = nil
        }
    }

    private func connectController(_ pad: GCController) {
        controller = pad
        lastDevice = .controller
        if #available(macOS 11.0, *), let h = pad.haptics,
           let eng = h.createEngine(withLocality: .default) {
            hapticEngine = eng
            try? eng.start()
        }
    }

    func keyDown(_ code: UInt16, characters: String?, isPlaying: Bool) {
        lastDevice = .keyboard
        downKeys.insert(code)
        pressedKeys.insert(code)

        if !isPlaying {
            if code == K.up || code == K.w { menuNav.up = true }
            if code == K.down || code == K.s { menuNav.down = true }
            if code == K.left || code == K.a { menuNav.left = true }
            if code == K.right || code == K.d { menuNav.right = true }
            if code == K.enter || code == K.ret || code == K.space { menuNav.confirm = true }
            if code == K.esc { menuNav.back = true }
        }
        if code == K.p || code == K.esc { menuNav.pause = true }
        _ = characters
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
            if down && !mouseDown { menuNav.confirm = true }
            mouseDown = down
        }
    }

    func clearAll() {
        downKeys.removeAll()
        pressedKeys.removeAll()
        menuNav = MenuNav()
        mouseDown = false
    }

    func wasPressed(_ code: UInt16) -> Bool { pressedKeys.contains(code) }

    func menu() -> MenuNav {
        var nav = menuNav
        if let pad = controller?.extendedGamepad {
            if pad.dpad.up.isPressed { nav.up = true }
            if pad.dpad.down.isPressed { nav.down = true }
        }
        return nav
    }

    func gameplayInput() -> InputState {
        var s = InputState()
        // Keyboard: modern Arrows/WASD + classic BBC Micro Z (left) / X (right) / Return (jump when moving, use when still)
        s.left = downKeys.contains(K.left) || downKeys.contains(K.a) || downKeys.contains(K.z)
        s.right = downKeys.contains(K.right) || downKeys.contains(K.d) || downKeys.contains(K.x)
        s.up = downKeys.contains(K.up) || downKeys.contains(K.w)
        s.down = downKeys.contains(K.down) || downKeys.contains(K.s)

        let movingHoriz = s.left || s.right
        let bbcReturnJustPressed = pressedKeys.contains(K.enter) || pressedKeys.contains(K.ret)
        let bbcReturnHeld = downKeys.contains(K.enter) || downKeys.contains(K.ret)

        s.jumpPressed = pressedKeys.contains(K.space) || (bbcReturnJustPressed && movingHoriz)
        s.jumpHeld = downKeys.contains(K.space) || (bbcReturnHeld && movingHoriz)
        s.usePressed = pressedKeys.contains(K.e) || (bbcReturnJustPressed && !movingHoriz)
        s.dropPressed = pressedKeys.contains(K.q) || pressedKeys.contains(K.c)
        s.restartPressed = pressedKeys.contains(K.r)
        s.cycleForm = pressedKeys.contains(K.tab)

        if pressedKeys.contains(K.num1) { s.morphTo = .wizard }
        else if pressedKeys.contains(K.num2) { s.morphTo = .cat }
        else if pressedKeys.contains(K.num3) { s.morphTo = .monkey }
        else if pressedKeys.contains(K.num4) { s.morphTo = .duck }

        if let pad = controller?.extendedGamepad {
            let lx = pad.leftThumbstick.xAxis.value
            let ly = pad.leftThumbstick.yAxis.value
            if pad.dpad.left.isPressed || lx < -0.35 { s.left = true }
            if pad.dpad.right.isPressed || lx > 0.35 { s.right = true }
            if pad.dpad.up.isPressed || ly > 0.4 { s.up = true }
            if pad.dpad.down.isPressed || ly < -0.4 { s.down = true }

            let jumpNow = pad.buttonA.isPressed
            if jumpNow && !prevPadJump { s.jumpPressed = true }
            if jumpNow { s.jumpHeld = true }
            prevPadJump = jumpNow

            let useNow = pad.buttonX.isPressed || pad.buttonB.isPressed
            if useNow && !prevPadUse { s.usePressed = true }
            prevPadUse = useNow

            let cycNow = pad.rightShoulder.isPressed
            if cycNow && !prevPadCycle { s.cycleForm = true }
            prevPadCycle = cycNow
        }

        if let pm = padMorphPressed {
            s.morphTo = pm
            padMorphPressed = nil
        }
        return s
    }

    func consumeControllerPauseEdge() -> Bool {
        guard let pad = controller?.extendedGamepad else { prevPadPause = false; return false }
        let now = pad.buttonMenu.isPressed
        let edge = now && !prevPadPause
        prevPadPause = now
        return edge
    }

    func endFrame() {
        pressedKeys.removeAll()
        menuNav = MenuNav()
    }

    func rumble(intensity: Float, sharpness: Float, duration: Double) {
        guard let hapticEngine else { return }
        let i = CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity)
        let s = CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
        let ev = CHHapticEvent(eventType: .hapticTransient, parameters: [i, s], relativeTime: 0, duration: duration)
        if let pat = try? CHHapticPattern(events: [ev], parameters: []),
           let player = try? hapticEngine.makePlayer(with: pat) {
            try? player.start(atTime: 0)
        }
    }

    func updateLightBar(form: ImogenForm, spellCollected: Bool) {
        guard #available(macOS 11.0, *), let light = controller?.light else { return }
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
