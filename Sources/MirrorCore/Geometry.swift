import CoreGraphics
import Foundation

public enum Format: String, CaseIterable {
  case wide, square, circle
  public var ratio: CGFloat { self == .wide ? 1.6 : 1 }
  public var icon: String {
    switch self {
    case .wide: return "rectangle"
    case .square: return "square"
    case .circle: return "circle"
    }
  }
}
public enum Geometry {
  public static func crop(_ bounds: CGRect, ratio: CGFloat, zoom: CGFloat) -> CGRect {
    let width = min(bounds.width, bounds.height * ratio) / max(1, zoom)
    let height = width / ratio
    return CGRect(
      x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
  }
  public static func frame(top: CGPoint, width: CGFloat, ratio: CGFloat, screen: CGRect) -> CGRect {
    let w = min(width, screen.width, screen.height * ratio)
    let h = w / ratio
    return CGRect(
      x: min(max(top.x - w / 2, screen.minX), screen.maxX - w),
      y: min(max(top.y - h, screen.minY), screen.maxY - h),
      width: w, height: h
    ).integral
  }
  public static func level(_ rms: Float) -> Double {
    min(1, max(0, 1 + 20 * log10(Double(max(rms, 0.00001))) / 54))
  }
}
