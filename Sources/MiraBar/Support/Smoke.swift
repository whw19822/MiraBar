#if DEBUG
  import SwiftUI
  extension Controller {
    // Uses only synthetic input. Never starts either capture device.
    func smoke() {
      model.state = .ask
      panel.center()
      panel.orderFrontRegardless()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
        guard panel.isVisible, isolated || status.button != nil,
          CommandLine.arguments.last?.hasSuffix(".png") == true
        else { exit(2) }
        let path = URL(fileURLWithPath: CommandLine.arguments.last!)
        @MainActor func render(_ target: URL) -> CGImage {
          let root = MirrorView(model: model, staticRender: true).frame(width: 480, height: 300)
          let render = ImageRenderer(content: root)
          render.scale = 2
          guard let image = render.cgImage, image.width == 960, image.height == 600,
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
          else { exit(3) }
          do { try data.write(to: target) } catch { exit(4) }
          return image
        }
        let image = render(path)
        model.state = .live
        model.grid = true
        _ = render(path.deletingPathExtension().appendingPathExtension("live.png"))
        model.state = .still
        model.photo = image
        model.marks = [
          Mark(
            color: .systemYellow, points: [CGPoint(x: 0.35, y: 0.45), CGPoint(x: 0.65, y: 0.55)])
        ]
        model.drawing = true
        _ = render(path.deletingPathExtension().appendingPathExtension("edit.png"))
        guard let marked = Photo.render(image, marks: model.marks, circle: true),
          let pixels = marked.dataProvider?.data, CFDataGetLength(pixels) > 0,
          let bytes = CFDataGetBytePtr(pixels), bytes[3] == 0
        else { exit(5) }
        model.marks = []
        model.photo = nil
        model.state = .live
        model.grid = false
        model.drawing = false
        model.interact()
        guard model.controlsVisible else { exit(7) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [self] in
          guard !model.controlsVisible || NSWorkspace.shared.isVoiceOverEnabled else { exit(8) }
          _ = render(path.deletingPathExtension().appendingPathExtension("idle.png"))
          model.interact()
          guard model.controlsVisible else { exit(9) }
          hide()
          guard !panel.isVisible, model.camera == nil, model.photo == nil, model.state == .idle
          else {
            exit(6)
          }
          NSApp.terminate(nil)
        }
      }
    }
  }

#endif
