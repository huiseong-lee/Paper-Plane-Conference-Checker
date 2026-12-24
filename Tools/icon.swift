import AppKit
// Usage: icon <output .iconset folder>
// A white paper plane on black. One wing is solid, the other is shaded with halftone dots. Small sizes use plain gray so they stay sharp.
let nose = NSPoint(x: 816, y: 820)
let leftWing = [nose, NSPoint(x: 196, y: 617), NSPoint(x: 347, y: 448)]
let rightWing = [nose, NSPoint(x: 373, y: 388), NSPoint(x: 389, y: 176)]

func path(_ points: [NSPoint]) -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: points[0])
    points.dropFirst().forEach(p.line)
    p.close()
    return p
}

/// Fills a wing with rows of dots that shrink from the nose to the tail.
func halftone(_ wing: [NSPoint], step: Double) {
    let tail = NSPoint(x: (wing[1].x + wing[2].x) / 2, y: (wing[1].y + wing[2].y) / 2)
    let length = hypot(tail.x - nose.x, tail.y - nose.y), dx = (tail.x - nose.x) / length, dy = (tail.y - nose.y) / length
    NSGraphicsContext.saveGraphicsState()
    path(wing).addClip()
    for i in 0...Int(length * 1.3 / step) { for j in -12...12 {
        let along = Double(i) * step, across = (Double(j) + (i % 2 == 0 ? 0 : 0.5)) * step
        let r = step * (0.66 - 0.4 * min(1, along / length))
        NSBezierPath(ovalIn: NSRect(x: nose.x + along * dx - across * dy - r, y: nose.y + along * dy + across * dx - r, width: 2 * r, height: 2 * r)).fill()
    } }
    NSGraphicsContext.restoreGraphicsState()
}

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    NSColor(white: 0.07, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()
    NSColor.white.setFill()
    path(leftWing).fill()
    if px > 32 {
        halftone(rightWing, step: px <= 64 ? 58 : px <= 128 ? 42 : 30)
    } else {
        NSColor(white: 0.55, alpha: 1).setFill()
        path(rightWing).fill()
    }
    return rep.representation(using: .png, properties: [:])!
}

let out = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for b in [16, 32, 128, 256, 512] {
    try! draw(b).write(to: URL(fileURLWithPath: "\(out)/icon_\(b)x\(b).png"))
    try! draw(b * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(b)x\(b)@2x.png"))
}
