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

        // Rounded macOS squircle with bright golden-amber & vibrant cathedral sapphire-turquoise illumination
        let pad: CGFloat = 86
        let box = CGRect(x: pad, y: pad, width: CGFloat(S) - pad * 2, height: CGFloat(S) - pad * 2)
        let squircle = CGPath(roundedRect: box, cornerWidth: 204, cornerHeight: 204, transform: nil)

        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.clip()

        // Warm sunlit sandstone -> radiant twilight sapphire-teal gradient (pops cleanly on both light & dark macOS Docks)
        let bgGrad = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 0.20, green: 0.34, blue: 0.56, alpha: 1),
            CGColor(red: 0.52, green: 0.42, blue: 0.30, alpha: 1),
            CGColor(red: 0.24, green: 0.17, blue: 0.14, alpha: 1)
        ] as CFArray, locations: [0, 0.54, 1])!
        ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: CGFloat(S) - pad), end: CGPoint(x: 512, y: pad), options: [])

        // Luminous warm golden halo behind Imogen's silhouette so hat/robe pop starkly at 64x64
        let warmHalo = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 1.0, green: 0.80, blue: 0.40, alpha: 0.88),
            CGColor(red: 0.88, green: 0.54, blue: 0.22, alpha: 0.44),
            CGColor(red: 0.20, green: 0.48, blue: 0.72, alpha: 0)
        ] as CFArray, locations: [0, 0.48, 1])!
        ctx.drawRadialGradient(warmHalo, startCenter: CGPoint(x: 420, y: 550), startRadius: 12,
                               endCenter: CGPoint(x: 420, y: 550), endRadius: 430, options: [])

        // Radiant cyan arcane portal glow behind right side
        let aura = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 0.52, green: 0.96, blue: 1.0, alpha: 0.85),
            CGColor(red: 0.24, green: 0.72, blue: 0.98, alpha: 0.34),
            CGColor(red: 0, green: 0, blue: 0, alpha: 0)
        ] as CFArray, locations: [0, 0.45, 1])!
        ctx.drawRadialGradient(aura, startCenter: CGPoint(x: 690, y: 560), startRadius: 10,
                               endCenter: CGPoint(x: 690, y: 560), endRadius: 360, options: [])

        func decodeB64(_ b64: String) -> CGImage? {
            guard let data = Data(base64Encoded: b64) as CFData?,
                  let src = CGImageSourceCreateWithData(data, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(src, 0, nil)
        }

        // Ancient carved gothic portal framing right half of icon
        if let portalB64 = SpriteBankData.hiResAlbedoPNG["portalVortex"],
           let portal = decodeB64(portalB64) {
            ctx.draw(portal, in: CGRect(x: 400, y: 128, width: 495, height: 615))
        }

        // Weathered sandstone parapet along very bottom
        if let stoneB64 = SpriteBankData.hiResAlbedoPNG["tileStone"],
           let stone = decodeB64(stoneB64) {
            for i in 0..<6 {
                ctx.draw(stone, in: CGRect(x: 82 + i * 154, y: 74, width: 158, height: 78))
            }
        }

        // Towering high-res Wizard bust filling ~78% of squircle height so he's unmistakable in Dock
        if let bust = decodeB64(SpriteBankData.appIconWizardBustPNG) {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 8, height: -8), blur: 24,
                          color: CGColor(red: 0.04, green: 0.03, blue: 0.05, alpha: 0.72))
            let aspect = CGFloat(bust.width) / max(1, CGFloat(bust.height))
            let bh: CGFloat = 760
            let bw = bh * aspect
            ctx.draw(bust, in: CGRect(x: 132, y: 112, width: bw, height: bh))
            ctx.restoreGState()
        }

        // Luminous sapphire crystal spell fragment & arcane sparkle beside staff tip
        if let spellB64 = SpriteBankData.hiResAlbedoPNG["spellFragment"],
           let spell = decodeB64(spellB64) {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 28, color: CGColor(red: 0.40, green: 0.96, blue: 1.0, alpha: 0.92))
            ctx.draw(spell, in: CGRect(x: 690, y: 490, width: 168, height: 245))
            ctx.restoreGState()
        }

        // Crisp radiant warm-gold & silver macOS bezel trim + subtle top inner gloss
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.setStrokeColor(CGColor(red: 0.94, green: 0.82, blue: 0.50, alpha: 0.96))
        ctx.setLineWidth(12)
        ctx.strokePath()
        ctx.restoreGState()

        guard let outImg = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, outImg, nil)
        CGImageDestinationFinalize(dest)
    }
}
