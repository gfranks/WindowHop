// Draws the app icon. Usage: make <output.iconset>
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}

func oval(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSBezierPath {
    NSBezierPath(ovalIn: NSRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h))
}

/// Artwork on a 1024-point canvas, following the macOS icon grid.
func draw() {
    let context = NSGraphicsContext.current!.cgContext
    let tile = rounded(100, 100, 824, 824, 185)
    NSGradient(colors: [color(0x2B1B8F), color(0x6A3DF0), color(0x22C7E8)], atLocations: [0, 0.5, 1], colorSpace: .sRGB)!
        .draw(in: tile, angle: 60)
    tile.addClip()

    color(0x120A4A, 0.35).setFill()
    oval(512, 212, 400, 46).fill()

    context.translateBy(x: 512, y: 512)
    context.rotate(by: -7 * .pi / 180)
    context.translateBy(x: -512, y: -512)

    context.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: color(0x120A4A, 0.45).cgColor)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    for (x, tilt) in [(412.0, 7.0), (612.0, -13.0)] {
        context.saveGState()
        context.translateBy(x: x, y: 560)
        context.rotate(by: tilt * .pi / 180)
        color(0xFFFFFF).setFill()
        rounded(-60, 0, 120, 270, 60).fill()
        color(0xFF9EC4).setFill()
        rounded(-28, 60, 56, 176, 28).fill()
        context.restoreGState()
    }
    let body = rounded(262, 270, 500, 370, 64)
    color(0xFFFFFF).setFill()
    body.fill()
    context.saveGState()
    body.addClip()
    color(0xE4E1FA).setFill()
    NSRect(x: 262, y: 548, width: 500, height: 92).fill()
    context.restoreGState()
    context.endTransparencyLayer()
    context.setShadow(offset: .zero, blur: 0, color: nil)

    for (x, hex) in [(322.0, 0xFF5F57), (376.0, 0xFEBC2E), (430.0, 0x28C840)] {
        color(hex).setFill()
        oval(x, 594, 36, 36).fill()
    }
    for x in [412.0, 612.0] {
        color(0x24195F).setFill()
        oval(x, 440, 54, 66).fill()
        color(0xFFFFFF).setFill()
        oval(x + 9, 456, 18, 20).fill()
        color(0xFF9EC4, 0.6).setFill()
        oval(x < 512 ? x - 58 : x + 58, 382, 58, 34).fill()
    }
    color(0xFF6FA5).setFill()
    oval(512, 392, 44, 32).fill()
    let mouth = NSBezierPath()
    mouth.move(to: NSPoint(x: 472, y: 356))
    mouth.curve(to: NSPoint(x: 512, y: 376), controlPoint1: NSPoint(x: 480, y: 330), controlPoint2: NSPoint(x: 508, y: 336))
    mouth.curve(to: NSPoint(x: 552, y: 356), controlPoint1: NSPoint(x: 516, y: 336), controlPoint2: NSPoint(x: 544, y: 330))
    mouth.lineWidth = 11
    mouth.lineCapStyle = .round
    color(0x24195F).setStroke()
    mouth.stroke()
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
    }
}
