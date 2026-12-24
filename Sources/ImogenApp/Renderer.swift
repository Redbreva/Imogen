import BBCFrame
import Metal
import MetalKit
import simd

struct SpriteInstance {
    var posSize: SIMD4<Float>
    var uv: SIMD4<Float>
    var color: SIMD4<Float>
    var extra: SIMD4<Float>
}

struct LightUniforms {
    var countModeFlip = SIMD4<Float>(0, 0, 0, 0)
    var ambientAndSkylights = SIMD4<Float>(0.12, 0.14, 0.22, 190)
    var skylightExtra = SIMD4<Float>(450, 0, 0, 0)
    var lightPos: (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>
    ) = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
    var lightCol: (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>
    ) = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)

    mutating func setLight(_ i: Int, pos: SIMD4<Float>, col: SIMD4<Float>) {
        switch i {
        case 0: lightPos.0 = pos; lightCol.0 = col
        case 1: lightPos.1 = pos; lightCol.1 = col
        case 2: lightPos.2 = pos; lightCol.2 = col
        case 3: lightPos.3 = pos; lightCol.3 = col
        case 4: lightPos.4 = pos; lightCol.4 = col
        case 5: lightPos.5 = pos; lightCol.5 = col
        case 6: lightPos.6 = pos; lightCol.6 = col
        case 7: lightPos.7 = pos; lightCol.7 = col
        case 8: lightPos.8 = pos; lightCol.8 = col
        case 9: lightPos.9 = pos; lightCol.9 = col
        case 10: lightPos.10 = pos; lightCol.10 = col
        case 11: lightPos.11 = pos; lightCol.11 = col
        default: break
        }
    }
}

struct DungeonUniforms {
    var cam = SIMD4<Float>(320, 256, 640, 512)
    var params = SIMD4<Float>(repeating: 0)
    var arenaUV = SIMD4<Float>(0, 0, 1, 1)
    var rockTint = SIMD4<Float>(0.22, 0.24, 0.30, 1)
    var glowTint = SIMD4<Float>(0.32, 0.78, 1.0, 1)
    var lights = LightUniforms()
}

struct CompositeUniforms {
    var a = SIMD4<Float>(0, 0.34, 0, 1) // mode, bloomAmt, time, fade
    var res = SIMD4<Float>(repeating: 0)
    var flash = SIMD4<Float>(repeating: 0)
    var arenaUV = SIMD4<Float>(0, 0, 1, 1)
}

enum RenderDisplayMode: Int, CaseIterable {
    case modern = 0, micro = 2

    var title: String {
        switch self {
        case .modern: return "HI-RES"
        case .micro: return "BBC MICRO"
        }
    }
}

final class FrameData {
    var dungeon = DungeonUniforms()
    var world: [SpriteInstance] = []
    var hud: [SpriteInstance] = []
    var worldXform = SIMD4<Float>(0, 0, 1, 1)
    var hudXform = SIMD4<Float>(0, 0, 1, 1)
    var arenaNormRect = SIMD4<Float>(0, 0, 1, 1)
    var composite = CompositeUniforms()
    /// The title page: the picture is blurred a little behind the lettering.
    var soft = false
    var overlay: [SpriteInstance] = []
    var overlayXform = SIMD4<Float>(0, 0, 1, 1)
    var picturePx = SIMD4<Float>(0, 0, 0, 0)

    func reset() {
        world.removeAll(keepingCapacity: true)
        hud.removeAll(keepingCapacity: true)
        overlay.removeAll(keepingCapacity: true)
    }
}

final class Renderer {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let atlas: Atlas
    private(set) var albedoTexture: MTLTexture!
    private(set) var normalTexture: MTLTexture!

    private lazy var titleBlur = TitleBlur(device: device)
    private var dungeonPSO: MTLRenderPipelineState!
    private var spritePSO: MTLRenderPipelineState!
    private var prefilterPSO: MTLRenderPipelineState!
    private var downPSO: MTLRenderPipelineState!
    private var upPSO: MTLRenderPipelineState!
    private var compositePSO: MTLRenderPipelineState!
    private var overlayPSO: MTLRenderPipelineState!
    private var linearClamp: MTLSamplerState!
    private var nearestClamp: MTLSamplerState!
    private var mipSampler: MTLSamplerState!

    private var sceneTex: MTLTexture?
    private var bloomTex: [MTLTexture] = []
    private var targetSize = (w: 0, h: 0)

    private let maxInstances = 24_000
    private var instanceBuffers: [MTLBuffer] = []
    private var bufferIndex = 0
    private let inflight = DispatchSemaphore(value: 3)

    let outputFormat: MTLPixelFormat = .bgra8Unorm_srgb
    let hdrFormat: MTLPixelFormat = .rgba16Float

    init?(device: MTLDevice) {
        self.device = device
        guard let q = device.makeCommandQueue() else { return nil }
        queue = q
        atlas = Atlas.build()
        do {
            try buildPipelines()
        } catch {
            NSLog("Imogen: shader build failed: \(error)")
            return nil
        }
        albedoTexture = uploadAtlasTexture(pixels: atlas.albedoPixels, format: .rgba8Unorm_srgb)
        normalTexture = uploadAtlasTexture(pixels: atlas.normalPixels, format: .rgba8Unorm)
        for _ in 0..<3 {
            guard let b = device.makeBuffer(length: MemoryLayout<SpriteInstance>.stride * maxInstances,
                                            options: .storageModeShared) else { return nil }
            instanceBuffers.append(b)
        }
    }

    private func buildPipelines() throws {
        let lib = try device.makeLibrary(source: shaderSource, options: nil)
        func pso(_ vertex: String, _ fragment: String, format: MTLPixelFormat, blend: Int) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: vertex)
            d.fragmentFunction = lib.makeFunction(name: fragment)
            let ca = d.colorAttachments[0]!
            ca.pixelFormat = format
            if blend == 1 {
                ca.isBlendingEnabled = true
                ca.rgbBlendOperation = .add
                ca.alphaBlendOperation = .add
                ca.sourceRGBBlendFactor = .one
                ca.sourceAlphaBlendFactor = .one
                ca.destinationRGBBlendFactor = .oneMinusSourceAlpha
                ca.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            } else if blend == 2 {
                ca.isBlendingEnabled = true
                ca.rgbBlendOperation = .add
                ca.alphaBlendOperation = .add
                ca.sourceRGBBlendFactor = .one
                ca.sourceAlphaBlendFactor = .one
                ca.destinationRGBBlendFactor = .one
                ca.destinationAlphaBlendFactor = .one
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        dungeonPSO = try pso("fullscreenVertex", "dungeonFragment", format: hdrFormat, blend: 0)
        spritePSO = try pso("spriteVertex", "spriteFragment", format: hdrFormat, blend: 1)
        prefilterPSO = try pso("fullscreenVertex", "bloomPrefilter", format: hdrFormat, blend: 0)
        downPSO = try pso("fullscreenVertex", "bloomDown", format: hdrFormat, blend: 0)
        upPSO = try pso("fullscreenVertex", "bloomUp", format: hdrFormat, blend: 2)
        compositePSO = try pso("fullscreenVertex", "compositeFragment", format: outputFormat, blend: 0)
        overlayPSO = try pso("spriteVertex", "overlayFragment", format: outputFormat, blend: 1)

        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear; sd.magFilter = .linear
        sd.sAddressMode = .clampToEdge; sd.tAddressMode = .clampToEdge
        linearClamp = device.makeSamplerState(descriptor: sd)!

        let nd = MTLSamplerDescriptor()
        nd.minFilter = .nearest; nd.magFilter = .nearest
        nd.sAddressMode = .clampToEdge; nd.tAddressMode = .clampToEdge
        nearestClamp = device.makeSamplerState(descriptor: nd)!

        sd.mipFilter = .linear
        mipSampler = device.makeSamplerState(descriptor: sd)!
    }

    private func uploadAtlasTexture(pixels: [UInt8], format: MTLPixelFormat) -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: atlas.width, height: atlas.height, mipmapped: true)
        d.usage = .shaderRead
        let tex = device.makeTexture(descriptor: d)!
        pixels.withUnsafeBytes { raw in
            tex.replace(region: MTLRegionMake2D(0, 0, atlas.width, atlas.height), mipmapLevel: 0,
                        withBytes: raw.baseAddress!, bytesPerRow: atlas.width * 4)
        }
        if let cb = queue.makeCommandBuffer(), let blit = cb.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: tex)
            blit.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()
        }
        return tex
    }

    private func ensureTargets(width: Int, height: Int) {
        guard width > 0, height > 0, (width, height) != targetSize else { return }
        targetSize = (width, height)
        func make(_ w: Int, _ h: Int) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: hdrFormat, width: max(1, w), height: max(1, h), mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            return device.makeTexture(descriptor: d)
        }
        sceneTex = make(width, height)
        bloomTex = []
        var w = width / 2, h = height / 2
        for _ in 0..<6 {
            if let t = make(w, h) { bloomTex.append(t) }
            w = max(1, w / 2)
            h = max(1, h / 2)
        }
    }

    func render(_ frame: FrameData, to target: MTLTexture, commandBuffer cb: MTLCommandBuffer) {
        let pic = frame.picturePx.z > 0
            ? (x: Int(frame.picturePx.x), y: Int(frame.picturePx.y), w: Int(frame.picturePx.z), h: Int(frame.picturePx.w))
            : (x: 0, y: 0, w: target.width, h: target.height)
        ensureTargets(width: pic.w, height: pic.h)
        guard var sceneTex else { return }

        inflight.wait()
        cb.addCompletedHandler { [inflight] _ in inflight.signal() }
        let buffer = instanceBuffers[bufferIndex]
        bufferIndex = (bufferIndex + 1) % instanceBuffers.count
        let worldCount = min(frame.world.count, maxInstances)
        let hudCount = min(frame.hud.count, maxInstances - worldCount)
        let overlayCount = min(frame.overlay.count, maxInstances - worldCount - hudCount)
        let base = buffer.contents().bindMemory(to: SpriteInstance.self, capacity: maxInstances)
        frame.world.withUnsafeBufferPointer { p in
            if worldCount > 0 { base.update(from: p.baseAddress!, count: worldCount) }
        }
        frame.hud.withUnsafeBufferPointer { p in
            if hudCount > 0 { (base + worldCount).update(from: p.baseAddress!, count: hudCount) }
        }
        frame.overlay.withUnsafeBufferPointer { p in
            if overlayCount > 0 { (base + worldCount + hudCount).update(from: p.baseAddress!, count: overlayCount) }
        }

        let tw = sceneTex.width, th = sceneTex.height
        let fullScissor = MTLScissorRect(x: 0, y: 0, width: tw, height: th)
        let sx = max(0, min(tw - 1, Int(floor(frame.arenaNormRect.x * Float(tw)))))
        let sy = max(0, min(th - 1, Int(floor(frame.arenaNormRect.y * Float(th)))))
        let sw = max(1, min(tw - sx, Int(ceil(frame.arenaNormRect.z * Float(tw)))))
        let sh = max(1, min(th - sy, Int(ceil(frame.arenaNormRect.w * Float(th)))))
        let arenaScissor = MTLScissorRect(x: sx, y: sy, width: sw, height: sh)

        var du = frame.dungeon
        var lu = du.lights
        var unlitLights = lu
        unlitLights.countModeFlip.y = 2 // force unlit for HUD overlay text cleanly

        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = sceneTex
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].storeAction = .store
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        if var enc = cb.makeRenderCommandEncoder(descriptor: rp) {
            enc.setScissorRect(fullScissor)
            enc.setRenderPipelineState(dungeonPSO)
            enc.setFragmentBytes(&du, length: MemoryLayout<DungeonUniforms>.stride, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

            let isMicro = Int(frame.composite.a.x + 0.5) == 2
            func sprites() {
                enc.setRenderPipelineState(spritePSO)
                enc.setFragmentTexture(albedoTexture, index: 0)
                enc.setFragmentTexture(normalTexture, index: 1)
            }
            sprites()
            enc.setFragmentSamplerState(isMicro ? nearestClamp : mipSampler, index: 0)
            if worldCount > 0 {
                enc.setScissorRect(arenaScissor)
                var x = frame.worldXform
                enc.setVertexBuffer(buffer, offset: 0, index: 0)
                enc.setVertexBytes(&x, length: 16, index: 1)
                enc.setFragmentBytes(&lu, length: MemoryLayout<LightUniforms>.stride, index: 0)
                enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: worldCount)
            }
            if frame.soft {
                enc.endEncoding()
                sceneTex = titleBlur.encode(sceneTex, in: cb)
                rp.colorAttachments[0].texture = sceneTex
                rp.colorAttachments[0].loadAction = .load
                guard let lettering = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
                enc = lettering
                sprites()
            }
            if hudCount > 0 {
                enc.setFragmentSamplerState(isMicro ? nearestClamp : mipSampler, index: 0)
                enc.setScissorRect(fullScissor)
                var x = frame.hudXform
                enc.setVertexBuffer(buffer, offset: MemoryLayout<SpriteInstance>.stride * worldCount, index: 0)
                enc.setVertexBytes(&x, length: 16, index: 1)
                enc.setFragmentBytes(&unlitLights, length: MemoryLayout<LightUniforms>.stride, index: 0)
                enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: hudCount)
            }
            enc.endEncoding()
        }

        func pass(_ dst: MTLTexture, _ src: MTLTexture, _ pso: MTLRenderPipelineState, _ params: SIMD4<Float>, load: Bool) {
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = dst
            d.colorAttachments[0].loadAction = load ? .load : .dontCare
            d.colorAttachments[0].storeAction = .store
            guard let enc = cb.makeRenderCommandEncoder(descriptor: d) else { return }
            var p = params
            enc.setRenderPipelineState(pso)
            enc.setFragmentTexture(src, index: 0)
            enc.setFragmentSamplerState(linearClamp, index: 0)
            enc.setFragmentBytes(&p, length: 16, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }

        if let b0 = bloomTex.first {
            pass(b0, sceneTex, prefilterPSO, .zero, load: false)
            for i in 1..<bloomTex.count {
                let s = bloomTex[i - 1]
                pass(bloomTex[i], s, downPSO, SIMD4(1 / Float(s.width), 1 / Float(s.height), 0, 0), load: false)
            }
            for i in stride(from: bloomTex.count - 1, through: 1, by: -1) {
                let s = bloomTex[i]
                pass(bloomTex[i - 1], s, upPSO, SIMD4(1 / Float(s.width), 1 / Float(s.height), 0.72, 0), load: true)
            }
        }

        let cp = MTLRenderPassDescriptor()
        cp.colorAttachments[0].texture = target
        cp.colorAttachments[0].loadAction = .clear
        cp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        cp.colorAttachments[0].storeAction = .store
        if let enc = cb.makeRenderCommandEncoder(descriptor: cp) {
            enc.setViewport(MTLViewport(originX: Double(pic.x), originY: Double(pic.y), width: Double(pic.w), height: Double(pic.h),
                                        znear: 0, zfar: 1))
            var u = frame.composite
            cuRes: do {
                u.res = SIMD4(Float(pic.w), Float(pic.h), 0, 0)
            }
            enc.setRenderPipelineState(compositePSO)
            enc.setFragmentTexture(sceneTex, index: 0)
            enc.setFragmentTexture(bloomTex.first ?? sceneTex, index: 1)
            enc.setFragmentSamplerState(linearClamp, index: 0)
            enc.setFragmentBytes(&u, length: MemoryLayout<CompositeUniforms>.stride, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

            if overlayCount > 0 {
                enc.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(target.width), height: Double(target.height),
                                            znear: 0, zfar: 1))
                enc.setRenderPipelineState(overlayPSO)
                enc.setVertexBuffer(buffer, offset: MemoryLayout<SpriteInstance>.stride * (worldCount + hudCount), index: 0)
                var x = frame.overlayXform
                enc.setVertexBytes(&x, length: 16, index: 1)
                enc.setFragmentTexture(albedoTexture, index: 0)
                enc.setFragmentSamplerState(mipSampler, index: 0)
                enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: overlayCount)
            }
            enc.endEncoding()
        }
    }
}
