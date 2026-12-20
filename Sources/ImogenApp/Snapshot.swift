import AppKit
import BBCFrame
import ImageIO
import ImogenCore
import Metal
import UniformTypeIdentifiers

/// Renders staged verification screenshots headlessly (`ImogenApp --snapshot <dir>`). Take the docs pictures with
/// `-controlMode keys` so the strip shows the default.
enum Snapshot {
    static func run(outputDirectory: String) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else {
            print("snapshot: no Metal device")
            return
        }
        let dir = URL(fileURLWithPath: outputDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let audio = AudioEngine()
        audio.masterMuted = true
        let input = InputManager()
        let scene = GameScene(renderer: renderer, audio: audio, input: input)
        // The BBC frame at 2x: a 2048 x 1536 picture over the 128-pixel strip.
        let points = FrameLayout.logical
        let px = (w: 2048, h: 1664)
        let layout = FrameLayout.fit(points)
        scene.debugSetView(layout.picture.size, pixelHeight: layout.picture.height * 2)
        scene.stripRect = layout.strip
        scene.hostViewSize = points
        let frame = FrameData()

        func shoot(_ name: String, target: GameScene? = nil) {
            let active = target ?? scene
            active.buildFrame(frame)
            frame.picturePx = layout.picturePixels(viewSize: points, targetWidth: px.w, targetHeight: px.h)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: renderer.outputFormat, width: px.w, height: px.h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: d), let cb = renderer.queue.makeCommandBuffer() else { return }
            renderer.render(frame, to: tex, commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()
            var bytes = [UInt8](repeating: 0, count: px.w * px.h * 4)
            tex.getBytes(&bytes, bytesPerRow: px.w * 4, from: MTLRegionMake2D(0, 0, px.w, px.h), mipmapLevel: 0)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let ctx = CGContext(data: &bytes, width: px.w, height: px.h, bitsPerComponent: 8, bytesPerRow: px.w * 4,
                                      space: cs, bitmapInfo: info), let img = ctx.makeImage() else { return }
            let url = dir.appendingPathComponent(name + ".png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
            print("wrote \(url.path)")
        }

        // Title screens (Hi-Res & BBC Micro)
        scene.debugPump(seconds: 0.4)
        shoot("00_title")
        scene.displayMode = .micro
        shoot("01_title_micro")
        scene.displayMode = .modern

        // Stage 1: Balloonacy (Hi-Res)
        scene.engine.jumpToLevel(1, playingImmediately: true)
        scene.debugPump(seconds: 0.25)
        shoot("02_balloonacy_hd")

        // Stage 2: Dripping Stuff (Hi-Res)
        scene.engine.jumpToLevel(2, playingImmediately: true)
        scene.debugPump(seconds: 0.25)
        shoot("03_dripping_hd")

        // Stage 4: Saxophobia (Hi-Res with Cat form showcase)
        scene.engine.jumpToLevel(4, playingImmediately: true)
        scene.debugPump(seconds: 0.1)
        scene.engine.update(dt: 1.0 / 60.0, input: InputState(morphTo: .cat))
        scene.debugPump(seconds: 0.2)
        shoot("04_saxophobia_hd")

        // Stage 14: Duck Egg Blues (Hi-Res with Monkey form)
        scene.engine.jumpToLevel(14, playingImmediately: true)
        scene.engine.update(dt: 1.0 / 60.0, input: InputState(morphTo: .monkey))
        scene.debugPump(seconds: 0.2)
        shoot("05_duck_egg_hd")

        // Stage 16: Time Flies Finale (Hi-Res)
        scene.engine.jumpToLevel(16, playingImmediately: true)
        scene.debugPump(seconds: 0.2)
        shoot("06_time_flies_hd")

        // Stage 1 & 2: Authentic BBC Micro Mode 4
        scene.displayMode = .micro
        scene.engine.jumpToLevel(1, playingImmediately: true)
        scene.debugPump(seconds: 0.1)
        shoot("07_bbc_micro_mode4")

        scene.engine.jumpToLevel(2, playingImmediately: true)
        scene.debugPump(seconds: 0.1)
        shoot("08_bbc_micro_dripping")

        // Plain Pause screen
        scene.displayMode = .modern
        scene.engine.jumpToLevel(1, playingImmediately: true)
        scene.debugPause()
        shoot("09_pause")
        scene.debugUnpause()

        // Stage 1: PS5 DualSense Controller + Zero-Waste Arcane Morph Wheel Showcase
        scene.displayMode = .modern
        scene.engine.jumpToLevel(1, playingImmediately: true)
        scene.debugControllerFamily = .playstation
        scene.debugMorphWheelSelection = .monkey
        scene.debugPump(seconds: 0.15)
        shoot("11_morph_wheel")
        scene.debugMorphWheelSelection = nil
        scene.debugControllerFamily = nil

        // Title Pages: Manual (F5), Controls (F6), Chambers & Passwords (F7)
        let titleScene = GameScene(renderer: renderer, audio: audio, input: input)
        titleScene.debugSetView(layout.picture.size, pixelHeight: layout.picture.height * 2)
        titleScene.stripRect = layout.strip
        titleScene.hostViewSize = points
        titleScene.debugPump(seconds: 0.2)

        titleScene.displayMode = .modern
        titleScene.debugShowControls()
        shoot("10_controls", target: titleScene)

        titleScene.displayMode = .modern
        titleScene.debugShowInstructions(page: 1)
        shoot("12_instructions_hd", target: titleScene)

        titleScene.displayMode = .micro
        titleScene.debugShowInstructions(page: 0)
        shoot("13_instructions_bbc_mode7", target: titleScene)

        titleScene.displayMode = .modern
        titleScene.debugShowInstructions(page: InstructionsBook.passwordsPageIndex)
        shoot("14_instructions_passwords", target: titleScene)
        titleScene.debugHideOverlays()

        scene.displayMode = .modern
        scene.engine.jumpToLevel(1, playingImmediately: true)
        scene.debugShowChambers(text: "SAXOPHOBIA")
        shoot("15_chambers")
        scene.displayMode = .micro
        shoot("15_bbc_chambers")
        scene.debugHideOverlays()

        scene.displayMode = .modern
        scene.engine.jumpToLevel(1, playingImmediately: true)
        scene.debugShowHint()
        shoot("16_hint_hd")

        scene.displayMode = .micro
        scene.engine.jumpToLevel(1, playingImmediately: true)
        scene.debugShowHint()
        shoot("17_hint_bbc")
        scene.debugHideOverlays()

        // Refined Monkey Showcase: Rope Climbing on Level 1 (Hi-Res)
        scene.displayMode = .modern
        scene.engine.jumpToLevel(1, playingImmediately: true)
        scene.debugPump(seconds: 0.05, input: InputState(morphTo: .monkey))
        scene.debugPump(seconds: 0.55, input: InputState(right: true))
        scene.debugPump(seconds: 0.70, input: InputState(up: true))
        shoot("18_monkey_climb_hd")

        // Refined Cat Showcases: Mid-Leap & Resting Sit on Level 4 Saxophobia (Hi-Res)
        scene.displayMode = .modern
        scene.engine.jumpToLevel(4, playingImmediately: true)
        scene.debugPump(seconds: 0.05, input: InputState(morphTo: .cat))
        scene.debugPump(seconds: 0.05, input: InputState(right: true, jumpPressed: true, jumpHeld: true))
        scene.debugPump(seconds: 0.22, input: InputState(right: true, jumpHeld: true))
        shoot("19_cat_leap_hd")

        scene.engine.jumpToLevel(4, playingImmediately: true)
        scene.debugPump(seconds: 0.15, input: InputState(morphTo: .cat))
        scene.debugSetCatStillTimer(3.0)
        shoot("20_cat_rest_hd")
        scene.debugSetCatStillTimer(0)

        // Refined Wizard Stride Showcase on Level 1 Balloonacy (Hi-Res)
        scene.displayMode = .modern
        scene.engine.jumpToLevel(1, playingImmediately: true)
        scene.debugPump(seconds: 0.42, input: InputState(right: true))
        shoot("21_wizard_walk_hd")

        // Refined Duck 6-Frame Flight Showcase on Level 16 Time Flies (Hi-Res)
        scene.displayMode = .modern
        scene.engine.jumpToLevel(16, playingImmediately: true)
        scene.debugPump(seconds: 0.05, input: InputState(morphTo: .duck))
        scene.debugPump(seconds: 0.05, input: InputState(right: true, jumpPressed: true))
        scene.debugPump(seconds: 0.17, input: InputState(right: true))
        shoot("22_duck_flight_hd")
    }
}
