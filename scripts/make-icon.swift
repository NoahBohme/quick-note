// Draws the Quick Note app icon into an .iconset folder.
// Usage: swift scripts/make-icon.swift build/AppIcon.iconset && iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

func draw(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(size) / 1024
    func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect { NSRect(x: x * s, y: y * s, width: w * s, height: h * s) }

    // Card with a soft shadow (Apple's icon grid: 824pt body inset 100pt).
    let card = NSBezierPath(roundedRect: r(100, 100, 824, 824), xRadius: 185 * s, yRadius: 185 * s)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowBlurRadius = 28 * s
    shadow.shadowOffset = NSSize(width: 0, height: -12 * s)
    shadow.set()
    color(0xFFC83D).setFill()
    card.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(0xFFE27A), ending: color(0xFFB21E))!.draw(in: card, angle: -90)

    // Header line, then body lines; one is "bold", one is short.
    let ink = color(0x4A3410)
    ink.setFill()
    NSBezierPath(roundedRect: r(220, 690, 420, 70), xRadius: 35 * s, yRadius: 35 * s).fill()
    ink.withAlphaComponent(0.55).setFill()
    for (y, w) in [(560.0, 584.0), (470.0, 520.0), (380.0, 584.0), (290.0, 330.0)] {
        NSBezierPath(roundedRect: r(220, y, w, 34), xRadius: 17 * s, yRadius: 17 * s).fill()
    }
    ink.setFill()
    NSBezierPath(roundedRect: r(220, 464, 200, 46), xRadius: 23 * s, yRadius: 23 * s).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! draw(size: base * scale).write(to: URL(fileURLWithPath: "\(outDir)/\(name)"))
    }
}
print("Wrote \(outDir)")
