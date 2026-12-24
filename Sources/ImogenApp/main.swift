import AppKit
import BBCAppShell
import BBCFrame
import ImogenCore
import MetalKit

final class GameView: MTKView {
    weak var inputManager: InputManager?
    var isPlayingProvider: (() -> Bool)?
    /// The scene, for the function-key strip under the picture.
    weak var scene: GameScene?
    /// Where the picture and the strip are in the view (set each frame).
    var layout = FrameLayout.fit(CGSize(width: 1024, height: 832))

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        // The pointer stays the ordinary arrow everywhere.
        addCursorRect(bounds, cursor: .arrow)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited,
                                                               .cursorUpdate],
                                       owner: self, userInfo: nil))
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.arrow.set() }

    override func mouseExited(with event: NSEvent) { scene?.stripHover = nil }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) { super.keyDown(with: event); return }
        inputManager?.keyDown(event.keyCode,
                              characters: event.isARepeat ? nil : event.charactersIgnoringModifiers,
                              isPlaying: isPlayingProvider?() ?? false,
                              isRepeat: event.isARepeat)
    }

    override func keyUp(with event: NSEvent) { inputManager?.keyUp(event.keyCode) }
    override func flagsChanged(with event: NSEvent) { inputManager?.flagsChanged(event.modifierFlags) }

    private func viewPoint(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }
    /// A point in the game picture's own points (the scene works in the picture, not the window).
    private func point(_ e: NSEvent) -> CGPoint {
        let p = viewPoint(e)
        return CGPoint(x: p.x - layout.picture.minX, y: p.y - layout.picture.minY)
    }

    override func mouseMoved(with event: NSEvent) {
        let p = viewPoint(event)
        scene?.stripHover = KeyStrip.hit(layout.strip, p)
        if layout.strip.contains(p) { return }
        inputManager?.mouseMoved(to: point(event), delta: hypot(event.deltaX, event.deltaY))
    }
    override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let vp = viewPoint(event)
        if layout.strip.contains(vp) {
            if let f = KeyStrip.fKeyNumber(at: vp, in: layout.strip) { scene?.pressKey(f) }
            return
        }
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

        window = BBCAppShell.makeWindow(BBCWindowConfig(title: "Imogen"), delegate: self)
        let rect = window.contentRect(forFrameRect: window.frame)

        scene = GameScene(renderer: r, audio: audio, input: input)
        scene?.restoreDisplayMode()
        scene.host = self

        view = GameView(frame: NSRect(origin: .zero, size: rect.size), device: device)
        view.colorPixelFormat = r.outputFormat
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 120
        view.inputManager = input
        view.scene = scene
        view.isPlayingProvider = { [weak self] in
            guard let self, let scene = self.scene,
                  scene.activePage == .none, !scene.isPaused else { return false }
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
        BBCAppShell.installStandardMenu(BBCMenuConfig(
            appName: "Imogen",
            onPauseResume: { [weak self] in self?.scene?.togglePause() },
            onEndGame: { [weak self] in self?.scene?.pressKey(11) },
            extraGameItems: [
                BBCMenuItemSpec(title: "New Quest (Classic Order)", keyEquivalent: "n") { [weak self] in
                    self?.scene?.startGame(shuffled: false)
                },
                BBCMenuItemSpec(title: "New Quest (Shuffled)") { [weak self] in
                    self?.scene?.startGame(shuffled: true)
                },
                BBCMenuItemSpec(title: "Restart Room", keyEquivalent: "r") { [weak self] in
                    self?.scene?.engine.restartCurrentLevel()
                },
                BBCMenuItemSpec(title: "Save Progress", keyEquivalent: "s") { [weak self] in
                    self?.scene?.triggerSaveIcon()
                },
                BBCMenuItemSpec(title: "Load Saved Progress", keyEquivalent: "l") { [weak self] in
                    self?.scene?.triggerLoadCheckpoint()
                },
                BBCMenuItemSpec(title: "Chambers & Passwords...", keyEquivalent: "k") { [weak self] in
                    self?.scene?.openChambersPage()
                },
                BBCMenuItemSpec(title: "Manual (1986 BBC BASIC)", keyEquivalent: "i") { [weak self] in
                    self?.scene?.openInstructions(page: 0)
                },
                BBCMenuItemSpec(title: "Mute Sound", keyEquivalent: "m") { [weak self] in
                    self?.scene?.toggleMute()
                },
            ],
            onToggleDisplayMode: { [weak self] in self?.scene?.cycleDisplayMode() },
            onToggleFullScreen: { [weak self] in self?.toggleFullScreen() }
        ))
        // Attach the dynamic Chamber Select submenu into the shared View menu.
        if let viewMenu = NSApp.mainMenu?.item(withTitle: "View")?.submenu {
            let levelSub = NSMenu(title: "Chamber Select")
            for lvl in LevelData.allLevels {
                let li = NSMenuItem(title: "\(lvl.number). \(lvl.title)", action: #selector(selectLevel(_:)), keyEquivalent: "")
                li.tag = lvl.number
                levelSub.addItem(li)
            }
            let levelMenu = NSMenuItem(title: "Chamber Select", action: nil, keyEquivalent: "")
            levelMenu.submenu = levelSub
            let insertAt = max(0, viewMenu.items.count - 1)
            viewMenu.insertItem(.separator(), at: insertAt)
            viewMenu.insertItem(levelMenu, at: insertAt + 1)
            viewMenu.insertItem(.separator(), at: insertAt + 2)
        }
    }

    @objc func selectLevel(_ sender: NSMenuItem) { scene.selectLevel(sender.tag) }
    @objc func toggleFullScreen() { window.toggleFullScreen(nil) }
    @objc func quitApp() { NSApp.terminate(nil) }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in mtkView: MTKView) {
        guard scene != nil else { return }
        let now = CACurrentMediaTime()
        let dt = now - lastTime
        lastTime = now
        let size = mtkView.bounds.size
        let layout = FrameLayout.fit(size)
        if layout.picture != view.layout.picture {
            view.layout = layout
            window.invalidateCursorRects(for: view)
        }
        let pxPerPoint = mtkView.drawableSize.height / max(1, size.height)
        scene.stripRect = layout.strip
        scene.hostViewSize = size
        scene.update(dt: dt, viewPoints: layout.picture.size, pixelHeight: layout.picture.height * pxPerPoint)
        scene.buildFrame(frame)
        frame.picturePx = layout.picturePixels(viewSize: size, targetWidth: Int(mtkView.drawableSize.width),
                                               targetHeight: Int(mtkView.drawableSize.height))
        guard let drawable = mtkView.currentDrawable, let cb = renderer.queue.makeCommandBuffer() else { return }
        renderer.render(frame, to: drawable.texture, commandBuffer: cb)
        cb.present(drawable)
        cb.commit()
    }
}

if BBCAppShell.handleStandardCLI(
    onIcon: { IconRenderer.write(to: $0.path) },
    onSnapshot: { Snapshot.run(outputDirectory: $0.path) }
) {
    exit(0)
} else {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
