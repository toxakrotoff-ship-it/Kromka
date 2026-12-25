import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = side * scale
        let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.current = ctx
        let factor = CGFloat(px) / 1024
        ctx.cgContext.scaleBy(x: factor, y: factor)
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
        }
        let base = box(86, 86, 852, 852, 200)
        NSGradient(
            starting: NSColor(srgbRed: 0.25, green: 0.28, blue: 0.39, alpha: 1),
            ending: NSColor(srgbRed: 0.065, green: 0.08, blue: 0.13, alpha: 1))!.draw(in: base, angle: -70)
        NSColor.white.withAlphaComponent(0.25).setStroke()
        base.lineWidth = 10
        base.stroke()
        NSColor(srgbRed: 0.42, green: 0.94, blue: 0.8, alpha: 1).setFill()
        box(225, 222, 160, 580, 68).fill()
        NSColor(srgbRed: 0.75, green: 0.71, blue: 1, alpha: 1).setFill()
        box(455, 544, 344, 258, 62).fill()
        NSColor.white.withAlphaComponent(0.88).setFill()
        box(455, 222, 344, 258, 62).fill()
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(file))
    }
}
