import AVFoundation
import SwiftUI

struct Feed: NSViewRepresentable {
  let camera: Camera
  let mirrored: Bool
  let zoom: CGFloat
  func makeNSView(context: Context) -> NSView {
    let view = LayerHost()
    view.wantsLayer = true
    view.layer?.masksToBounds = true
    view.layer?.addSublayer(camera.preview)
    view.preview = camera.preview
    return view
  }
  func updateNSView(_ nsView: NSView, context: Context) {
    guard let host = nsView as? LayerHost else { return }
    host.scale = zoom
    host.flip = mirrored
    host.needsLayout = true
  }
  private final class LayerHost: NSView {
    weak var preview: AVCaptureVideoPreviewLayer?
    var scale: CGFloat = 1
    var flip = false
    override func layout() {
      super.layout()
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      preview?.bounds = CGRect(origin: .zero, size: bounds.size)
      preview?.position = CGPoint(x: bounds.midX, y: bounds.midY)
      preview?.setAffineTransform(CGAffineTransform(scaleX: flip ? -scale : scale, y: scale))
      CATransaction.commit()
    }
  }
}
struct DragSurface: NSViewRepresentable {
  let model: Mirror
  func makeNSView(context: Context) -> Surface {
    let view = Surface()
    view.model = model
    return view
  }
  func updateNSView(_ nsView: Surface, context: Context) {}
  final class Surface: NSView {
    weak var model: Mirror?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func rightMouseDown(with event: NSEvent) { model?.menu() }
    override func scrollWheel(with event: NSEvent) {
      guard let model else { return }
      let delta = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.007 : 0.10)
      if event.modifierFlags.contains(.option) {
        model.resize(delta * 120)
      } else if model.state == .live {
        model.zoom = min(4, max(1, model.zoom + delta))
      }
    }
    override func magnify(with event: NSEvent) {
      guard let model, model.state == .live else { return }
      model.zoom = min(4, max(1, model.zoom * (1 + event.magnification)))
    }
  }
}
