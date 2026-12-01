import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO

/// Registers all HiRes Albedo + Normal-Map sprite pairs, authentic 1986 BBC Mode 4 line sprites,
/// additive lighting FX sprites, and the gothic IMOGEN marquee logo.
enum Art {
    typealias Add = (String, Int, Int, CGSize?, @escaping (CGContext) -> Void, ((CGContext) -> Void)?) -> Void

    static func register(_ add: Add) {
        let d64 = CGSize(width: 64, height: 64)

        add("white", 8, 8, nil, { ctx in
            ctx.setFillColor(.white)
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }, nil)
        add("dot", 64, 64, d64, { drawDot($0) }, nil)
        add("ring", 96, 96, d64, { drawRing($0) }, nil)
        add("flare", 128, 128, d64, { drawFlare($0) }, nil)
        add("spark", 48, 24, CGSize(width: 48, height: 24), { drawSpark($0) }, nil)
        add("vignetteBar", 64, 16, CGSize(width: 64, height: 16), { drawVignetteBar($0) }, nil)
        add("reticle", 48, 48, CGSize(width: 32, height: 32), { drawReticle($0) }, nil)
        add("logo", 1024, 240, CGSize(width: 1024, height: 240), { drawLogo($0) }, nil)

        var normalImages: [String: CGImage] = [:]
        for (key, b64) in SpriteBankData.hiResNormalPNG {
            if let img = decodeCGImage(b64) { normalImages[key] = img }
        }

        for (key, b64) in SpriteBankData.hiResAlbedoPNG {
            guard let img = decodeCGImage(b64) else { continue }
            let norm = normalImages[key]
            add(key, img.width, img.height, nil, { ctx in
                ctx.interpolationQuality = .high
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
            }, norm.map { n in
                return { ctx in
                    ctx.interpolationQuality = .high
                    ctx.draw(n, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
                }
            })
        }

        for (key, b64) in SpriteBankData.bbcMode4PNG {
            guard let img = decodeCGImage(b64) else { continue }
            add(key, img.width, img.height, nil, { ctx in
                ctx.interpolationQuality = .none
                ctx.setShouldAntialias(false)
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
            }, nil)
        }
    }

    private static func decodeCGImage(_ b64: String) -> CGImage? {
        guard let data = Data(base64Encoded: b64) as CFData?,
              let src = CGImageSourceCreateWithData(data, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        return img
    }

    private static func drawDot(_ ctx: CGContext) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let grad = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 1),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.4),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0)
        ] as CFArray, locations: [0, 0.35, 1])!
        ctx.drawRadialGradient(grad, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                               endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
    }

    private static func drawRing(_ ctx: CGContext) {
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
        ctx.setLineWidth(3.5)
        ctx.strokeEllipse(in: CGRect(x: 6, y: 6, width: 52, height: 52))
    }

    private static func drawFlare(_ ctx: CGContext) {
        drawDot(ctx)
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.85))
        ctx.fill(CGRect(x: 2, y: 30, width: 60, height: 4))
        ctx.fill(CGRect(x: 30, y: 2, width: 4, height: 60))
    }

    private static func drawSpark(_ ctx: CGContext) {
        ctx.setFillColor(.white)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 12))
        p.addQuadCurve(to: CGPoint(x: 48, y: 12), control: CGPoint(x: 24, y: 2))
        p.addQuadCurve(to: CGPoint(x: 0, y: 12), control: CGPoint(x: 24, y: 22))
        ctx.addPath(p)
        ctx.fillPath()
    }

    private static func drawVignetteBar(_ ctx: CGContext) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let grad = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 0),
            CGColor(red: 1, green: 1, blue: 1, alpha: 1),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0)
        ] as CFArray, locations: [0, 0.5, 1])!
        ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 64, y: 0), options: [])
    }

    private static func drawReticle(_ ctx: CGContext) {
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
        ctx.setLineWidth(2)
        ctx.strokeEllipse(in: CGRect(x: 7, y: 7, width: 18, height: 18))
    }

    private static func drawLogo(_ ctx: CGContext) {
        let title = "IMOGEN"
        let font = CTFontCreateWithName("Cinzel-Bold" as CFString, 136, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0.94, green: 0.86, blue: 0.62, alpha: 1),
            NSAttributedString.Key(kCTKernAttributeName as String): 18
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: title, attributes: attrs))
        var width: CGFloat = 0
        width = CTLineGetTypographicBounds(line, nil, nil, nil)
        let x = (1024 - width) * 0.5
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -5), blur: 18, color: CGColor(red: 0.32, green: 0.88, blue: 1.0, alpha: 0.72))
        ctx.textPosition = CGPoint(x: x, y: 66)
        CTLineDraw(line, ctx)
        ctx.restoreGState()

        // Engraved tarnished silver hairline rule below IMOGEN
        let cs = CGColorSpaceCreateDeviceRGB()
        let grad = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 0.45, green: 0.72, blue: 0.92, alpha: 0),
            CGColor(red: 0.85, green: 0.78, blue: 0.56, alpha: 0.92),
            CGColor(red: 0.45, green: 0.72, blue: 0.92, alpha: 0)
        ] as CFArray, locations: [0, 0.5, 1])!
        ctx.clip(to: CGRect(x: 160, y: 40, width: 704, height: 3))
        ctx.drawLinearGradient(grad, start: CGPoint(x: 160, y: 41), end: CGPoint(x: 864, y: 41), options: [])
    }
}
