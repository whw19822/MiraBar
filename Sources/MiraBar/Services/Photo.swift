import AppKit

struct Mark: Identifiable {
  let id = UUID()
  let color: NSColor
  var points = [CGPoint]()
}

enum Photo {
  static func render(_ photo: CGImage, marks: [Mark], circle: Bool) -> CGImage? {
    let width = CGFloat(photo.width)
    let height = CGFloat(photo.height)
    guard
      let context = CGContext(
        data: nil, width: photo.width, height: photo.height,
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    let rect = CGRect(x: 0, y: 0, width: width, height: height)
    if circle {
      context.addEllipse(in: rect)
      context.clip()
    }
    context.draw(photo, in: rect)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setLineWidth(width * 0.009)
    for mark in marks {
      context.setStrokeColor(mark.color.cgColor)
      context.addLines(
        between: mark.points.map { CGPoint(x: $0.x * width, y: (1 - $0.y) * height) })
      context.strokePath()
    }
    return context.makeImage()
  }
}
