import AppKit
import ImogenCore
import MetalKit

final class GameView: MTKView {
    weak var inputManager: InputManager?
    var isPlayingProvider: (() -> Bool)?

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) { super.keyDown(with: event); return }
        inputManager?.keyDown(event.keyCode,
                              characters: event.isARepeat ? nil : event.charactersIgnoringModifiers,
                              isPlaying: isPlayingProvider?() ?? false)
    }

    override func keyUp(with event: NSEvent) { inputManager?.keyUp(event.keyCode) }
    override func flagsChanged(with event: NSEvent) { inputManager?.flagsChanged(event.modifierFlags) }

    private func point(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }

    override func mouseMoved(with event: NSEvent) {
        inputManager?.mouseMoved(to: point(event), delta: hypot(event.deltaX, event.deltaY))
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        inputManager?.mouseMoved(to: point(event), delta: 10)
        inputManager?.mouseButton(0, down: true)
    }

    override func mouseUp(with event: NSEvent) {
        inputManager?.mouseButton(0, down: false)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, MTKViewDelegate, GameSceneHost, NSWindowDelegate {
    var window: NSWindow!
    var view: GameView!
    var renderer: Renderer!
    var scene: GameScene!
    let input = InputManager()
    let audio = AudioEngine()
    let frame = FrameData()
    var lastTime = CACurrentMediaTime()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let device = MTLCreateSystemDefaultDevice(), let r = Renderer(device: device) else {
            let alert = NSAlert()
            alert.messageText = "Imogen requires a Metal graphics device."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        renderer = r
        buildMenu()

        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w = min(1440, screen.width * 0.92), h = min(900, screen.height * 0.92)
        let rect = NSRect(x: screen.midX - w / 2, y: screen.midY - h / 2, width: w, height: h)
        window = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "IMOGEN"
        window.collectionBehavior = [.fullScreenPrimary]
        window.contentMinSize = NSSize(width: 800, height: 600)
        window.backgroundColor = .black
        window.delegate = self
        window.acceptsMouseMovedEvents = true

        scene = GameScene(renderer: r, audio: audio, input: input)
        scene.host = self

        view = GameView(frame: NSRect(origin: .zero, size: rect.size), device: device)
        view.colorPixelFormat = r.outputFormat
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 120
        view.inputManager = input
        view.isPlayingProvider = { [weak self] in
            guard let self, let scene = self.scene,
                  !scene.showInstructions, !scene.showPasswordPrompt,
                  !scene.showStatusOverlay, !scene.isPaused else { return false }
            if case .playing = scene.engine.phase { return true }
            return false
        }
        view.delegate = self
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)

        audio.start()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidResignActive(_ notification: Notification) {
        scene?.pauseIfPlaying()
        input.clearAll()
    }

    private func buildMenu() {
        let bar = NSMenu()
        let appItem = NSMenuItem(); bar.addItem(appItem)
        let app = NSMenu()
        app.addItem(withTitle: "Quit Imogen", action: #selector(quitApp), keyEquivalent: "q")
        appItem.submenu = app

        let gameItem = NSMenuItem(title: "Game", action: nil, keyEquivalent: ""); bar.addItem(gameItem)
        let game = NSMenu(title: "Game")
        game.addItem(withTitle: "New Quest (Classic Order)", action: #selector(newGameOrder), keyEquivalent: "n")
        game.addItem(withTitle: "New Quest (Shuffled)", action: #selector(newGameShuffled), keyEquivalent: "")
        game.addItem(withTitle: "Restart Room", action: #selector(restartRoom), keyEquivalent: "r")
        game.addItem(withTitle: "Save Progress", action: #selector(saveProgress), keyEquivalent: "s")
        game.addItem(withTitle: "Load Saved Progress", action: #selector(loadProgress), keyEquivalent: "l")
        game.addItem(withTitle: "Enter Password / Warp...", action: #selector(openPassword), keyEquivalent: "k")
        game.addItem(withTitle: "Chamber Status & Progress", action: #selector(toggleStatus), keyEquivalent: "")
        game.addItem(withTitle: "Instructions (1986 Manual)", action: #selector(showInstructionsMenu), keyEquivalent: "i")
        game.addItem(withTitle: "Pause / Resume", action: #selector(togglePause), keyEquivalent: "p")
        game.addItem(withTitle: "Mute Sound", action: #selector(toggleMute), keyEquivalent: "m")
        gameItem.submenu = game

        let viewItem = NSMenuItem(title: "View", action: nil, keyEquivalent: ""); bar.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        for m in RenderDisplayMode.allCases {
            let item = NSMenuItem(title: m.title, action: #selector(selectMode(_:)), keyEquivalent: "")
            item.tag = m.rawValue
            viewMenu.addItem(item)
        }
        viewMenu.addItem(.separator())
        let levelSub = NSMenu(title: "Chamber Select")
        for lvl in LevelData.allLevels {
            let li = NSMenuItem(title: "\(lvl.number). \(lvl.title)", action: #selector(selectLevel(_:)), keyEquivalent: "")
            li.tag = lvl.number
            levelSub.addItem(li)
        }
        let levelMenu = NSMenuItem(title: "Chamber Select", action: nil, keyEquivalent: "")
        levelMenu.submenu = levelSub
        viewMenu.addItem(levelMenu)
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Toggle Full Screen", action: #selector(toggleFullScreen), keyEquivalent: "f")
        viewItem.submenu = viewMenu
        NSApp.mainMenu = bar
    }

    @objc func newGameOrder() { scene.startGame(shuffled: false) }
    @objc func newGameShuffled() { scene.startGame(shuffled: true) }
    @objc func restartRoom() { scene.engine.restartCurrentLevel() }
    @objc func saveProgress() { scene.triggerSaveIcon() }
    @objc func loadProgress() { scene.triggerLoadCheckpoint() }
    @objc func openPassword() { scene.openPasswordPrompt() }
    @objc func toggleStatus() { scene.toggleStatusOverlay() }
    @objc func showInstructionsMenu() { scene.openInstructions(page: 0) }
    @objc func togglePause() { scene.togglePause() }
    @objc func toggleMute() { scene.toggleMute() }
    @objc func selectMode(_ sender: NSMenuItem) {
        if let m = RenderDisplayMode(rawValue: sender.tag) { scene.displayMode = m }
    }
    @objc func selectLevel(_ sender: NSMenuItem) { scene.selectLevel(sender.tag) }
    @objc func toggleFullScreen() { window.toggleFullScreen(nil) }
    @objc func quitApp() { NSApp.terminate(nil) }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard scene != nil else { return }
        let now = CACurrentMediaTime()
        let dt = now - lastTime
        lastTime = now
        scene.update(dt: dt, viewPoints: view.bounds.size, pixelHeight: view.drawableSize.height)
        scene.buildFrame(frame)
        guard let drawable = view.currentDrawable, let cb = renderer.queue.makeCommandBuffer() else { return }
        renderer.render(frame, to: drawable.texture, commandBuffer: cb)
        cb.present(drawable)
        cb.commit()
    }
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    Snapshot.run(outputDirectory: args[i + 1])
} else if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
    IconRenderer.write(to: args[i + 1])
} else {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
