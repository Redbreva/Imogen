import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum IconRenderer {
    static func write(to path: String) {
        let S = 1024
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S * 4,
                                  space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }

        ctx.clear(CGRect(x: 0, y: 0, width: S, height: S))

        // Rounded macOS squircle gothic midnight backdrop
        let pad: CGFloat = 96
        let box = CGRect(x: pad, y: pad, width: CGFloat(S) - pad * 2, height: CGFloat(S) - pad * 2)
        let squircle = CGPath(roundedRect: box, cornerWidth: 196, cornerHeight: 196, transform: nil)

        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.clip()

        let bgGrad = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 0.04, green: 0.06, blue: 0.12, alpha: 1),
            CGColor(red: 0.10, green: 0.14, blue: 0.24, alpha: 1),
            CGColor(red: 0.03, green: 0.04, blue: 0.08, alpha: 1)
        ] as CFArray, locations: [0, 0.48, 1])!
        ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: CGFloat(S) - pad), end: CGPoint(x: 512, y: pad), options: [])

        // Arcane cyan portal aura
        let aura = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 0.35, green: 0.92, blue: 1.0, alpha: 0.58),
            CGColor(red: 0.20, green: 0.55, blue: 0.90, alpha: 0.18),
            CGColor(red: 0, green: 0, blue: 0, alpha: 0)
        ] as CFArray, locations: [0, 0.45, 1])!
        ctx.drawRadialGradient(aura, startCenter: CGPoint(x: 640, y: 540), startRadius: 10,
                               endCenter: CGPoint(x: 640, y: 540), endRadius: 340, options: [])

        func decodeSprite(_ key: String) -> CGImage? {
            guard let b64 = SpriteBankData.hiResAlbedoPNG[key],
                  let data = Data(base64Encoded: b64) as CFData?,
                  let src = CGImageSourceCreateWithData(data, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(src, 0, nil)
        }

        if let portal = decodeSprite("portalVortex") {
            ctx.draw(portal, in: CGRect(x: 470, y: 245, width: 350, height: 440))
        }
        if let stone = decodeSprite("tileStone") {
            for i in 0..<5 {
                ctx.draw(stone, in: CGRect(x: 112 + i * 160, y: 120, width: 164, height: 84))
            }
        }
        if let wiz = decodeSprite("wizardIdle") {
            ctx.draw(wiz, in: CGRect(x: 205, y: 200, width: 310, height: 470))
        }
        if let spell = decodeSprite("spellFragment") {
            ctx.draw(spell, in: CGRect(x: 585, y: 420, width: 130, height: 160))
        }

        // Tarnished silver border trim
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.setStrokeColor(CGColor(red: 0.85, green: 0.78, blue: 0.54, alpha: 0.88))
        ctx.setLineWidth(8)
        ctx.strokePath()
        ctx.restoreGState()

        guard let outImg = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, outImg, nil)
        CGImageDestinationFinalize(dest)
    }
}
