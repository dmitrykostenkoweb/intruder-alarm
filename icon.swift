import AppKit

// Draws the app icon (dark rounded tile, red alarm beacon) into an .iconset folder.
let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func render(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let size = CGFloat(pixels)
    let inset = size * 0.1
    let tile = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
    let path = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225)
    NSGradient(
        starting: NSColor(white: 0.20, alpha: 1), ending: NSColor(white: 0.07, alpha: 1))!
        .draw(in: path, angle: -90)
    // Beacon: light rays, a red dome and its base.
    func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
        NSPoint(x: tile.minX + tile.width * x, y: tile.minY + tile.height * y)
    }
    NSColor(red: 1, green: 0.45, blue: 0.38, alpha: 1).setStroke()
    for degrees in stride(from: 20.0, through: 160.0, by: 35.0) {
        let angle = degrees * .pi / 180
        let ray = NSBezierPath()
        ray.lineWidth = tile.width * 0.045
        ray.lineCapStyle = .round
        ray.move(to: point(0.5 + 0.29 * cos(angle), 0.45 + 0.29 * sin(angle)))
        ray.line(to: point(0.5 + 0.38 * cos(angle), 0.45 + 0.38 * sin(angle)))
        ray.stroke()
    }
    NSColor(red: 0.95, green: 0.18, blue: 0.16, alpha: 1).setFill()
    let dome = NSBezierPath()
    dome.move(to: point(0.29, 0.31))
    dome.line(to: point(0.29, 0.45))
    dome.appendArc(withCenter: point(0.5, 0.45), radius: tile.width * 0.21, startAngle: 180, endAngle: 0, clockwise: true)
    dome.line(to: point(0.71, 0.31))
    dome.close()
    dome.fill()
    NSColor(white: 0.92, alpha: 1).setFill()
    let base = NSRect(origin: point(0.22, 0.2), size: NSSize(width: tile.width * 0.56, height: tile.height * 0.1))
    NSBezierPath(roundedRect: base, xRadius: base.height * 0.35, yRadius: base.height * 0.35).fill()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: output.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: output.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
