import AppKit

// Draw at each native icon size so the document and check remain sharp in Finder.
let directory = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = size * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 100, y: CGFloat(pixels) / 100)
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 7, y: 7, width: 86, height: 86), xRadius: 20, yRadius: 20)
    let navy = NSColor(srgbRed: 0.07, green: 0.2, blue: 0.61, alpha: 1)
    NSGradient(starting: navy, ending: NSColor.systemBlue)!.draw(in: tile, angle: 65)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSRect(x: 29, y: 22, width: 42, height: 56), xRadius: 6, yRadius: 6)
      .fill()
    navy.setFill()
    for (y, w) in [(64, 19), (54, 26), (44, 14)] {
      NSBezierPath(roundedRect: NSRect(x: 37, y: y, width: w, height: 4), xRadius: 2, yRadius: 2)
        .fill()
    }
    NSColor(srgbRed: 0.07, green: 0.76, blue: 0.61, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 49, y: 16, width: 34, height: 34)).fill()
    let tick = NSBezierPath()
    tick.move(to: NSPoint(x: 58, y: 33))
    tick.line(to: NSPoint(x: 64, y: 27))
    tick.line(to: NSPoint(x: 75, y: 39))
    tick.lineCapStyle = .round
    tick.lineJoinStyle = .round
    tick.lineWidth = 4
    NSColor.white.setStroke()
    tick.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: directory.appendingPathComponent(name))
  }
}
