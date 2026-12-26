// CleanerAwake app icon + logo. Regenerate with: swift design/icon/render.swift [output-dir]
// Sibling of the other Cleaner apps' icons: same squircle, lighting, white strokes, one glass pane, one glossy accent.
// Writes AppIcon.icns, preview.png, logo.png and logo@2x.png next to this script (or into output-dir).
// Draws in a 1024-unit space (y down), body 824x824 per Apple's macOS icon grid.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: srgb, components: [
        CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, a,
    ])!
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: srgb, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
}

func squircle(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
}

extension CGContext {
    func scoped(_ body: () -> Void) { saveGState(); body(); restoreGState() }

    func linear(_ g: CGGradient, _ a: CGPoint, _ b: CGPoint) {
        drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func radial(_ g: CGGradient, _ c: CGPoint, _ r: CGFloat) {
        drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [.drawsAfterEndLocation])
    }
}

func render(_ px: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(px) / 1024
    ctx.translateBy(x: 0, y: CGFloat(px))
    ctx.scaleBy(x: s, y: -s)
    func shadow(_ dy: CGFloat, _ blur: CGFloat, _ alpha: CGFloat) {
        ctx.setShadow(offset: CGSize(width: 0, height: -dy * s), blur: blur * s, color: rgb(0x000000, alpha))
    }

    let small = px <= 32       // 16 and 32 px: bolder glyph, no fine detail
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = squircle(body, 185.4)

    // Standard macOS icon drop shadow.
    ctx.scoped {
        shadow(10, 22, 0.32)
        ctx.addPath(shape); ctx.setFillColor(rgb(0x0B1540)); ctx.fillPath()
    }

    // Body: midnight -> navy -> indigo, with a soft top-left glow and bottom shade.
    ctx.scoped {
        ctx.addPath(shape); ctx.clip()
        ctx.linear(gradient([(0, rgb(0x101C52)), (0.5, rgb(0x1B2B74)), (1, rgb(0x3346B0))]),
                   CGPoint(x: 140, y: 100), CGPoint(x: 884, y: 924))
        ctx.radial(gradient([(0, rgb(0xFFFFFF, 0.30)), (1, rgb(0xFFFFFF, 0))]), CGPoint(x: 260, y: 130), 620)
        ctx.linear(gradient([(0, rgb(0x060B26, 0)), (1, rgb(0x060B26, 0.28))]),
                   CGPoint(x: 0, y: 560), CGPoint(x: 0, y: 924))
        // Glass rim light.
        ctx.addPath(shape); ctx.setLineWidth(small ? 20 : 9); ctx.replacePathWithStrokedPath(); ctx.clip()
        ctx.linear(gradient([(0, rgb(0xFFFFFF, 0.7)), (0.45, rgb(0xFFFFFF, 0.06)), (1, rgb(0xFFFFFF, 0.3))]),
                   CGPoint(x: 0, y: 100), CGPoint(x: 0, y: 924))
    }


    // An open eye (white outline) with a glossy sky-blue iris, and a glass pane lifted off its upper right.
    // Small sizes: bolder stroke, no pane.
    let lw: CGFloat = px <= 16 ? 128 : small ? 96 : 64
    let mid = CGPoint(x: 512, y: 540)
    let reach: CGFloat = small ? 300 : 304      // half the eye's width
    let bulge: CGFloat = small ? 380 : 330      // control point offset: the lids rise half of this
    let iris: CGFloat = px <= 16 ? 96 : small ? 104 : 100
    let eye = CGMutablePath()
    eye.move(to: CGPoint(x: mid.x - reach, y: mid.y))
    eye.addQuadCurve(to: CGPoint(x: mid.x + reach, y: mid.y), control: CGPoint(x: mid.x, y: mid.y - bulge))
    eye.addQuadCurve(to: CGPoint(x: mid.x - reach, y: mid.y), control: CGPoint(x: mid.x, y: mid.y + bulge))
    eye.closeSubpath()

    ctx.scoped {
        shadow(small ? 0 : 10, small ? 0 : 22, 0.28)
        ctx.setStrokeColor(rgb(0xFFFFFF))
        ctx.setLineJoin(.round)
        ctx.addPath(eye)
        ctx.setLineWidth(lw); ctx.strokePath()
    }

    // Floating glass pane.
    if !small {
        let rect = CGRect(x: 560, y: 212, width: 290, height: 258)
        let pane = squircle(rect, 50)
        ctx.scoped {   // shadow only, under a translucent sheet
            ctx.addRect(CGRect(x: 0, y: 0, width: 1024, height: 1024)); ctx.addPath(pane); ctx.clip(using: .evenOdd)
            shadow(16, 36, 0.3)
            ctx.addPath(pane); ctx.setFillColor(rgb(0x000000)); ctx.fillPath()
        }
        ctx.scoped {
            ctx.addPath(pane); ctx.clip()
            ctx.linear(gradient([(0, rgb(0xFFFFFF, 0.42)), (1, rgb(0xFFFFFF, 0.10))]),
                       CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY))
            ctx.addPath(pane); ctx.setLineWidth(8); ctx.replacePathWithStrokedPath(); ctx.clip()
            ctx.linear(gradient([(0, rgb(0xFFFFFF, 0.95)), (0.6, rgb(0xFFFFFF, 0.15)), (1, rgb(0xFFFFFF, 0.45))]),
                       CGPoint(x: 0, y: rect.minY), CGPoint(x: 0, y: rect.maxY))
        }
    }

    // The iris: a glossy sky-blue disc.
    let disc = CGRect(x: mid.x - iris, y: mid.y - iris, width: iris * 2, height: iris * 2)
    ctx.scoped {
        shadow(small ? 0 : 12, small ? 0 : 24, 0.35)
        ctx.setFillColor(rgb(0x63D7FF)); ctx.fillEllipse(in: disc)
    }
    ctx.scoped {
        ctx.addEllipse(in: disc); ctx.clip()
        ctx.linear(gradient([(0, rgb(0xA6EBFF)), (1, rgb(0x2FBDF2))]), CGPoint(x: 0, y: disc.minY), CGPoint(x: 0, y: disc.maxY))
        if !small {
            // Specular highlight + rim.
            ctx.radial(gradient([(0, rgb(0xFFFFFF, 0.65)), (1, rgb(0xFFFFFF, 0))]), CGPoint(x: mid.x - 30, y: disc.minY + 36), 90)
            ctx.addEllipse(in: disc); ctx.setLineWidth(8); ctx.replacePathWithStrokedPath(); ctx.clip()
            ctx.linear(gradient([(0, rgb(0xFFFFFF, 0.55)), (0.5, rgb(0xFFFFFF, 0)), (1, rgb(0xFFFFFF, 0.25))]),
                       CGPoint(x: 0, y: disc.minY), CGPoint(x: 0, y: disc.maxY))
        }
    }
    return ctx.makeImage()!
}

func write(_ image: CGImage, _ url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "failed to write \(url.path)")
}

let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let out = CommandLine.arguments.count > 1 ? URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true) : here
let fm = FileManager.default
try fm.createDirectory(at: out, withIntermediateDirectories: true)

// The app has no asset catalog: build AppIcon.icns from a temporary iconset; scripts/bundle.sh copies it.
let iconset = fm.temporaryDirectory.appendingPathComponent("CleanerAwake-\(getpid())/AppIcon.iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: iconset.deletingLastPathComponent()) }
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        write(render(pt * scale), iconset.appendingPathComponent("icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
    }
}
let icns = out.appendingPathComponent("AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", "-o", icns.path, iconset.path]
try iconutil.run()
iconutil.waitUntilExit()
precondition(iconutil.terminationStatus == 0, "iconutil failed")

write(render(1024), out.appendingPathComponent("preview.png"))
// In-app logo (README, About window): 256 pt at 1x and 2x.
write(render(256), out.appendingPathComponent("logo.png"))
write(render(512), out.appendingPathComponent("logo@2x.png"))
print("Wrote AppIcon.icns, preview.png, logo.png and logo@2x.png to \(out.path)")
