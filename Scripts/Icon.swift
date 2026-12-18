import AppKit

// Build the icon locally at the native pixel size for each macOS scale.
let output = URL(fileURLWithPath: "build/AppIcon.iconset")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let tint = NSColor(srgbRed: 27 / 255.0, green: 100 / 255.0, blue: 191 / 255.0, alpha: 1)
for points in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = points * scale
    let size = CGFloat(pixels)
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let rect = NSRect(x: size * 0.07, y: size * 0.07, width: size * 0.86, height: size * 0.86)
    let shape = NSBezierPath(roundedRect: rect, xRadius: size * 0.2, yRadius: size * 0.2)
    NSGradient(
      starting: tint.blended(withFraction: 0.18, of: .white)!,
      ending: tint.blended(withFraction: 0.24, of: .black)!)!.draw(in: shape, angle: -90)
    let mark = NSAttributedString(
      string: "⌕",
      attributes: [
        .font: NSFont.monospacedSystemFont(ofSize: size * 0.37, weight: .bold),
        .foregroundColor: NSColor.white,
      ])
    mark.draw(at: NSPoint(x: (size - mark.size().width) / 2, y: (size - mark.size().height) / 2))
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 2 ? "@2x" : ""
    try rep.representation(using: .png, properties: [:])!.write(
      to: output.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
  }
}
