import AppKit

let folder = CommandLine.arguments[1]
// Render the same vector drawing at each resolution used by the macOS icon set.
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let transform = NSAffineTransform()
        transform.scale(by: CGFloat(n) / 1024)
        transform.concat()
        let tile = NSBezierPath(roundedRect: NSRect(x: 95, y: 95, width: 834, height: 834), xRadius: 190, yRadius: 190)
        let dark = NSColor(srgbRed: 0.035, green: 0.09, blue: 0.16, alpha: 1)
        let blue = NSColor(srgbRed: 0.07, green: 0.35, blue: 0.4, alpha: 1)
        NSGradient(starting: dark, ending: blue)!.draw(in: tile, angle: 65)
        let gold = NSColor(srgbRed: 1, green: 0.78, blue: 0.39, alpha: 1)
        gold.setStroke()
        let ring = NSBezierPath(ovalIn: NSRect(x: 215, y: 215, width: 594, height: 594))
        ring.lineWidth = 32
        ring.stroke()
        let cursor = NSBezierPath()
        cursor.move(to: NSPoint(x: 350, y: 737))
        for (x,y) in [(750,496),(575,456),(707,240),(586,172),(464,396),(352,269)] {
            cursor.line(to: NSPoint(x: x, y: y))
        }
        cursor.close()
        cursor.lineJoinStyle = .round
        cursor.lineWidth = 54
        dark.setStroke()
        cursor.stroke()
        NSGradient(starting: gold, ending: .white)!.draw(in: cursor, angle: 115)
        let suffix = scale == 2 ? "@2x" : ""
        let path = "\(folder)/icon_\(size)x\(size)\(suffix).png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}
