import AppKit

let out = URL(fileURLWithPath: ".build/MiraBar.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let w = s * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: w, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(w) / 1024, y: CGFloat(w) / 1024)
    func color(_ hex: Int) -> NSColor {
      NSColor(
        srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    func fill(_ p: NSBezierPath, _ colors: [Int], _ angle: CGFloat) {
      NSGradient(colors: colors.map(color))!.draw(in: p, angle: angle)
    }
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 98, y: 98, width: 828, height: 828), xRadius: 190, yRadius: 190)
    ctx.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowOffset = NSSize(width: 0, height: -15)
    shadow.shadowBlurRadius = 25
    shadow.set()
    color(0x102632).setFill()
    tile.fill()
    ctx.restoreGraphicsState()
    fill(tile, [0x467484, 0x183242, 0x091921], -63)
    tile.lineWidth = 6
    NSColor.white.withAlphaComponent(0.19).setStroke()
    tile.stroke()
    let rim = NSBezierPath(ovalIn: NSRect(x: 218, y: 215, width: 588, height: 588))
    fill(rim, [0xeaffff, 0xacffed, 0x489d9f, 0xaffaec], -59)
    fill(
      NSBezierPath(ovalIn: NSRect(x: 252, y: 249, width: 520, height: 520)),
      [0x1f737d, 0x86e4d4, 0xe0fff8], 53)
    let star = NSBezierPath()
    star.move(to: NSPoint(x: 700, y: 855))
    star.curve(
      to: NSPoint(x: 846, y: 709), controlPoint1: NSPoint(x: 720, y: 742),
      controlPoint2: NSPoint(x: 733, y: 729))
    star.curve(
      to: NSPoint(x: 700, y: 563), controlPoint1: NSPoint(x: 733, y: 689),
      controlPoint2: NSPoint(x: 720, y: 676))
    star.curve(
      to: NSPoint(x: 554, y: 709), controlPoint1: NSPoint(x: 680, y: 676),
      controlPoint2: NSPoint(x: 667, y: 689))
    star.curve(
      to: NSPoint(x: 700, y: 855), controlPoint1: NSPoint(x: 667, y: 729),
      controlPoint2: NSPoint(x: 680, y: 742))
    star.lineWidth = 36
    star.lineJoinStyle = .round
    color(0x224151).setStroke()
    star.stroke()
    NSColor.white.setFill()
    star.fill()
    for (x, y, d) in [(365, 465, 150), (425, 387, 108)] {
      let line = NSBezierPath()
      line.move(to: NSPoint(x: x, y: y))
      line.line(to: NSPoint(x: x + d, y: y + d))
      line.lineWidth = 39
      line.lineCapStyle = .round
      NSColor.white.withAlphaComponent(0.88).setStroke()
      line.stroke()
    }
    ctx.flushGraphics()
    let name = "icon_\(s)x\(s)" + (scale == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: out.appendingPathComponent(name))
  }
}
func word(_ count: Int) -> Data {
  var size = UInt32(count).bigEndian
  return withUnsafeBytes(of: &size) { Data($0) }
}
var entries = Data()
for (id, name) in [
  ("icp4", "16x16"), ("ic11", "16x16@2x"), ("icp5", "32x32"), ("ic12", "32x32@2x"),
  ("ic07", "128x128"), ("ic13", "128x128@2x"), ("ic08", "256x256"), ("ic14", "256x256@2x"),
  ("ic09", "512x512"), ("ic10", "512x512@2x"),
] {
  let bytes = try Data(contentsOf: out.appendingPathComponent("icon_" + name + ".png"))
  entries.append(Data(id.utf8) + word(bytes.count + 8) + bytes)
}
try (Data("icns".utf8) + word(8 + entries.count) + entries).write(
  to: URL(fileURLWithPath: "Resources/MiraBar.icns"))
