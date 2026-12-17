import CoreGraphics
import Foundation
import MirrorCore
import Testing

@Test func wide() {
  let frame = CGRect(x: 0, y: 0, width: 1920, height: 1080)
  #expect(
    Geometry.crop(frame, ratio: 1.6, zoom: 1) == CGRect(x: 96, y: 0, width: 1728, height: 1080))
}
@Test func portrait() {
  #expect(
    Geometry.crop(CGRect(x: 0, y: 0, width: 1080, height: 1920), ratio: 1, zoom: 2)
      == CGRect(x: 270, y: 690, width: 540, height: 540))
}
@Test func secondaryMonitor() {
  let screen = CGRect(x: -1200, y: 120, width: 1200, height: 700)
  for p in [CGPoint(x: -1300, y: 450), CGPoint.zero, CGPoint(x: 900, y: 1400)] {
    for f in Format.allCases {
      #expect(screen.contains(Geometry.frame(top: p, width: 900, ratio: f.ratio, screen: screen)))
    }
  }
}
@Test func level() {
  #expect(Geometry.level(0) == 0)
  #expect(Geometry.level(1.1) == 1)
  #expect(Geometry.level(0.5) > Geometry.level(0.1))
}
