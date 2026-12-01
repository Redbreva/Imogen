import Foundation
import simd

final class Effects {
    struct Particle {
        var sprite: String
        var p, v: SIMD2<Float>
        var size: SIMD2<Float>
        var life, maxLife: Float
        var col: RGBA
        var grav: Float
    }

    struct Light {
        var p: SIMD2<Float>
        var radius: Float
        var intensity: Float
        var life: Float
        var maxLife: Float
        var color: RGBA
    }

    var particles: [Particle] = []
    var lights: [Light] = []
    var screenFlash = SIMD4<Float>(repeating: 0)
    private var seed: UInt64 = 0x51A7F319

    init() {
        spawnDustMotes(count: 26)
    }

    func rand() -> Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Float((seed >> 33) & 0xFFFF) / 65536
    }

    func r(_ lo: Float, _ hi: Float) -> Float { lo + (hi - lo) * rand() }

    func reset() {
        particles.removeAll(keepingCapacity: true)
        lights.removeAll(keepingCapacity: true)
        screenFlash = .zero
        spawnDustMotes(count: 26)
    }

    func spawnDustMotes(count: Int) {
        for _ in 0..<count {
            particles.append(Particle(
                sprite: "dot",
                p: SIMD2(r(24, 616), r(32, 468)),
                v: SIMD2(r(-6, 6), r(-8, -2)),
                size: SIMD2(r(2, 4), r(2, 4)),
                life: r(2.0, 5.0),
                maxLife: 5.0,
                col: glow(color(0.55, 0.78, 1.0), 0.14),
                grav: 0
            ))
        }
    }

    func flash(_ c: RGBA, strength: Float = 0.5) {
        screenFlash = SIMD4(c.x, c.y, c.z, 0) * strength
    }

    func morphSwirl(at p: SIMD2<Float>, col: RGBA) {
        lights.append(Light(p: p, radius: 145, intensity: 1.5, life: 0.42, maxLife: 0.42, color: col))
        for i in 0..<20 {
            let a = Float(i) * (.pi * 2 / 20) + r(-0.15, 0.15)
            let sp = r(40, 140)
            particles.append(Particle(
                sprite: i % 3 == 0 ? "flare" : "dot",
                p: p,
                v: SIMD2(cosf(a), sinf(a)) * sp,
                size: SIMD2(6, 6),
                life: 0.42,
                maxLife: 0.42,
                col: glow(col, 0.85),
                grav: -35
            ))
        }
    }

    func burst(at p: SIMD2<Float>, color col: RGBA, count: Int = 18, speed: Float = 180) {
        lights.append(Light(p: p, radius: 165, intensity: 1.8, life: 0.45, maxLife: 0.45, color: col))
        for _ in 0..<count {
            let a = r(0, .pi * 2), sp = r(speed * 0.3, speed)
            particles.append(Particle(
                sprite: "spark",
                p: p,
                v: SIMD2(cosf(a), sinf(a)) * sp,
                size: SIMD2(r(7, 13), r(3, 5)),
                life: r(0.28, 0.60),
                maxLife: 0.60,
                col: glow(col, 0.9),
                grav: 240
            ))
        }
    }

    func splash(at p: SIMD2<Float>, col: RGBA) {
        for _ in 0..<14 {
            let a = r(0.25, .pi - 0.25), sp = r(45, 135)
            particles.append(Particle(
                sprite: "dot",
                p: p,
                v: SIMD2(cosf(a) * r(-1, 1), sinf(a)) * sp,
                size: SIMD2(4.5, 4.5),
                life: 0.45,
                maxLife: 0.45,
                col: glow(col, 0.8),
                grav: 320
            ))
        }
    }

    func update(dt: Float) {
        screenFlash *= expf(-dt * 8)
        for i in particles.indices {
            particles[i].v.y -= particles[i].grav * dt
            particles[i].p += particles[i].v * dt
            particles[i].life -= dt
        }
        particles.removeAll { $0.life <= 0 }
        if particles.count < 24 {
            spawnDustMotes(count: 24 - particles.count)
        }
        for i in lights.indices { lights[i].life -= dt }
        lights.removeAll { $0.life <= 0 }
    }

    func draw(into b: inout SpriteBatch) {
        for p in particles {
            let k = max(0, p.life / p.maxLife)
            let rot = p.sprite == "spark" ? atan2f(p.v.y, p.v.x) : 0
            b.sprite(p.sprite, x: p.p.x, y: p.p.y, w: p.size.x * (0.4 + 0.6 * k), h: p.size.y * (0.4 + 0.6 * k),
                     rotation: rot, color: p.col * k)
        }
    }
}
