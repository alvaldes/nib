// Renders Resources/AppIcon.icns: run `swift scripts/make-icon.swift` from the repo root.
import AppKit

func render(size: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // macOS icon grid: 824/1024 body, ~185/1024 corner radius.
    let scale = size / 1024
    let body = CGRect(x: 100 * scale, y: 100 * scale, width: 824 * scale, height: 824 * scale)
    let shape = NSBezierPath(roundedRect: body, xRadius: 185 * scale, yRadius: 185 * scale)

    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -10 * scale)
    shadow.shadowBlurRadius = 20 * scale
    shadow.set()
    NSColor.black.setFill()
    shape.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    NSGradient(colors: [
        NSColor(red: 0.36, green: 0.42, blue: 1.00, alpha: 1),
        NSColor(red: 0.62, green: 0.30, blue: 0.95, alpha: 1),
    ])!.draw(in: shape, angle: -60)

    // Stroke drawn by the pen.
    let stroke = NSBezierPath()
    stroke.move(to: CGPoint(x: 230 * scale, y: 300 * scale))
    stroke.curve(to: CGPoint(x: 470 * scale, y: 330 * scale),
                 controlPoint1: CGPoint(x: 300 * scale, y: 220 * scale),
                 controlPoint2: CGPoint(x: 400 * scale, y: 400 * scale))
    stroke.lineWidth = 34 * scale
    stroke.lineCapStyle = .round
    NSColor.white.withAlphaComponent(0.55).setStroke()
    stroke.stroke()

    let config = NSImage.SymbolConfiguration(pointSize: 430 * scale, weight: .semibold)
        .applying(.init(paletteColors: [.white]))
    if let symbol = NSImage(systemSymbolName: "pencil.tip", accessibilityDescription: nil)?
        .withSymbolConfiguration(config) {
        let s = symbol.size
        let origin = CGPoint(x: (size - s.width) / 2 - 50 * scale, y: (size - s.height) / 2 - 20 * scale)
        NSGraphicsContext.current?.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: size / 2, yBy: size / 2)
        transform.rotate(byDegrees: 135)
        transform.translateX(by: -size / 2, yBy: -size / 2)
        transform.concat()
        symbol.draw(in: CGRect(origin: origin, size: s))
        NSGraphicsContext.current?.restoreGraphicsState()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(size: CGFloat(base)).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(size: CGFloat(base * 2)).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try process.run()
process.waitUntilExit()
try render(size: 512).write(to: URL(fileURLWithPath: "Resources/AppIcon-preview.png"))
print(process.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
