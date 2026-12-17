import AVFoundation
import MirrorCore
import SwiftUI

private let mint = Color(red: 0.49, green: 0.96, blue: 0.84)
private final class Interaction: ObservableObject {
  @Published var hover = false
  var drawing = false
}
struct MirrorView: View {
  @ObservedObject var model: Mirror
  var staticRender = false
  @StateObject private var interaction = Interaction()
  private var round: Bool { model.format == .circle }
  private var visible: Bool {
    model.controlsVisible || (model.state != .live && model.state != .still)
  }
  var body: some View {
    GeometryReader { geo in
      let shape = RoundedRectangle(
        cornerRadius: round ? geo.size.height / 2 : 22, style: round ? .circular : .continuous)
      ZStack {
        LinearGradient(
          colors: [
            Color(red: 0.095, green: 0.155, blue: 0.18), Color(red: 0.05, green: 0.063, blue: 0.09),
          ], startPoint: .topLeading, endPoint: .bottomTrailing)
        RadialGradient(
          colors: [mint.opacity(0.13), .clear], center: UnitPoint(x: 0.5, y: 0.22), startRadius: 0,
          endRadius: geo.size.width * 0.43)
        if let camera = model.camera {
          Feed(camera: camera, mirrored: model.mirrored, zoom: model.zoom).id(
            ObjectIdentifier(camera)
          )
          .opacity(model.state == .live ? 1 : 0)
        }
        if let photo = model.photo {
          Image(decorative: photo, scale: 1).resizable()
        }
        if model.grid && model.state == .live {
          Path { p in
            for f in [CGFloat(1) / 3, CGFloat(2) / 3] {
              let x = f * geo.size.width
              let y = f * geo.size.height
              p.move(to: CGPoint(x: x, y: 0))
              p.addLine(to: CGPoint(x: x, y: geo.size.height))
              p.move(to: CGPoint(x: 0, y: y))
              p.addLine(to: CGPoint(x: geo.size.width, y: y))
            }
          }.stroke(.white.opacity(0.44), lineWidth: 0.75)
        }
        if !staticRender { DragSurface(model: model) }
        if model.state == .still { canvas(geo.size) }
        prompt
        if visible {
          VStack(spacing: 0) {
            header.padding(.horizontal, round ? geo.size.width * 0.26 : 12).padding(
              .top, round ? 30 : 12)
            Spacer()
            if model.state == .live { controls.padding(.bottom, round ? 44 : 15) }
            if model.state == .still { editBar.padding(.bottom, round ? 44 : 15) }
          }
          .transition(.opacity)
        }
        if let notice = model.notice {
          Text(notice).font(.system(size: 13, weight: .medium)).padding(.horizontal, 14).padding(
            .vertical, 8
          )
          .background(.black.opacity(0.72), in: Capsule()).allowsHitTesting(false)
        }
      }
      .frame(width: geo.size.width, height: geo.size.height)
      .foregroundStyle(.white)
      .clipShape(shape)
      .overlay(shape.strokeBorder(.white.opacity(0.21), lineWidth: 1).allowsHitTesting(false))
      .onContinuousHover { phase in
        if case .active = phase { model.interact() }
      }
      .environment(\.colorScheme, .dark)
    }
  }

  @ViewBuilder var prompt: some View {
    switch model.state {
    case .idle, .live, .still: EmptyView()
    case .starting: ProgressView().controlSize(.small)
    default:
      VStack(spacing: 8) {
        ZStack {
          Circle().fill(
            LinearGradient(
              colors: [mint.opacity(0.20), mint.opacity(0.035)], startPoint: .topLeading,
              endPoint: .bottomTrailing))
          Circle().strokeBorder(mint.opacity(0.30), lineWidth: 1)
          Image(systemName: "camera.aperture").font(.system(size: 28, weight: .light))
            .foregroundStyle(mint)
        }.frame(width: 54, height: 54).padding(.bottom, 3)
        Text("MiraBar").font(.system(size: 22, weight: .semibold, design: .rounded))
        Text(detail).multilineTextAlignment(.center).font(.system(size: 12)).foregroundStyle(
          .white.opacity(0.74)
        )
        .lineLimit(2).frame(maxWidth: 285)
        Button {
          if case .failed = model.state { model.open() } else { model.request() }
        } label: {
          Text(action).font(.system(size: 13, weight: .semibold)).foregroundStyle(
            Color.black.opacity(0.84)
          )
          .padding(.vertical, 8).padding(.horizontal, 20).background(mint, in: Capsule())
        }.buttonStyle(.plain).padding(.top, 7)
      }
    }
  }
  var detail: String {
    switch model.state {
    case .failed(let text): return text
    case .denied:
      return tr("请允许 MiraBar 使用摄像头，然后重新打开镜子。", "Allow camera access, then reopen the mirror.")
    default:
      return tr("只在打开镜子时使用摄像头，画面留在本机。", "Your camera runs only while open. Video stays local.")
    }
  }
  var action: String {
    switch model.state {
    case .failed: return tr("重试", "Try again")
    case .denied: return tr("打开系统设置", "Open System Settings")
    default: return tr("启用摄像头", "Enable camera")
    }
  }
  var header: some View {
    HStack(spacing: 6) {
      Tool("xmark", tr("关闭  Esc", "Close  Esc"), run: model.dismiss).capsule()
      if !round {
        Tool("pin.fill", tr("置顶  P", "Pin  P"), on: model.pinned, run: model.pin).capsule()
      }
      Spacer()
      if model.state == .still && model.camera != nil && !round {
        Text(tr("快速重拍", "Quick retake")).font(.system(size: 11, weight: .medium))
          .padding(.horizontal, 10).frame(height: 30).capsule()
      }
      if model.state == .live, model.meter != nil {
        HStack(spacing: 2) {
          ForEach(0..<12, id: \.self) { n in
            Capsule().fill(
              Double(n) < model.level * 12 ? (n > 9 ? Color.orange : mint) : .white.opacity(0.2)
            )
            .frame(width: 3, height: CGFloat(5 + n))
          }
        }.frame(height: 30).padding(.horizontal, 10).capsule().help(tr("麦克风电平", "Mic level"))
      }
      if model.state == .live && (!round || model.meter == nil) {
        Tool("sun.max.fill", tr("边缘光与视频效果  L", "Edge Light & video effects  L"), run: model.effects)
          .capsule()
      }
      if !round && model.state == .live {
        Button {
          model.zoom = 1
        } label: {
          Text(String(format: "%.1f×", model.zoom)).monospacedDigit().font(
            .system(size: 12, weight: .medium)
          ).padding(.horizontal, 10).frame(height: 30)
        }.buttonStyle(.plain).capsule().help(
          tr("滚动或捏合缩放，点按复位", "Scroll or pinch to zoom. Click to reset."))
      }
      Tool("ellipsis", tr("选项", "Options"), run: model.menu).capsule()
    }
  }
  var controls: some View {
    HStack(spacing: 12) {
      HStack(spacing: 3) {
        Tool(
          "arrow.left.and.right.righttriangle.left.righttriangle.right", tr("镜像  M", "Mirror  M"),
          on: model.mirrored
        ) { model.mirrored.toggle() }
        Tool("grid", tr("构图线  G", "Grid  G"), on: model.grid) { model.grid.toggle() }
      }.padding(4).capsule()
      Button(action: model.snap) {
        Circle().fill(.white.opacity(model.snapping ? 0.45 : 1)).padding(4)
          .overlay(Circle().strokeBorder(.white, lineWidth: 2))
          .frame(width: 44, height: 44).shadow(color: .black.opacity(0.32), radius: 3)
      }.buttonStyle(.plain).help(tr("拍照  空格", "Take photo  Space")).accessibilityLabel(
        tr("拍照", "Take photo"))
      HStack(spacing: 3) {
        Tool(
          "mic.fill", tr("测试麦克风", "Check microphone"), on: model.meter != nil, run: model.toggleMic)
        Tool(model.format.icon, tr("切换形状", "Change shape")) {
          model.showFormat(
            model.format == .wide ? .square : model.format == .square ? .circle : .wide)
        }
      }.padding(4).capsule()
    }
  }
  var editBar: some View {
    VStack(spacing: 6) {
      if model.drawing {
        HStack(spacing: 9) {
          ForEach([NSColor.systemYellow, .systemPink, .white, .black], id: \.self) { color in
            Button {
              model.ink = color
            } label: {
              Circle().fill(Color(nsColor: color)).frame(width: 15, height: 15).padding(2)
                .overlay(Circle().stroke(.white.opacity(model.ink == color ? 1 : 0.2)))
            }.buttonStyle(.plain)
          }
        }.padding(8).capsule()
      }
      HStack(spacing: 6) {
        Tool("arrow.uturn.backward", tr("重拍", "Retake"), run: model.retake)
        Tool("pencil.tip", tr("标注", "Draw"), on: model.drawing) { model.drawing.toggle() }
        Tool("arrow.uturn.left.circle", tr("撤销", "Undo")) { _ = model.marks.popLast() }.disabled(
          model.marks.isEmpty)
        Divider().frame(height: 16)
        Tool("doc.on.doc", tr("复制", "Copy")) { model.export(save: false) }
        Tool("square.and.arrow.down", tr("保存为 PNG  ⌘S", "Save PNG  ⌘S")) {
          model.export(save: true)
        }
        Tool(
          model.addingToPhotos ? "hourglass" : "photo.badge.plus",
          tr("存入「照片」  ⇧⌘S", "Add to Photos  ⇧⌘S"), on: true, run: model.saveToPhotos
        )
        .disabled(model.addingToPhotos)
      }.padding(5).capsule()
    }
  }
  func canvas(_ size: CGSize) -> some View {
    Canvas { context, _ in
      for mark in model.marks {
        var path = Path()
        path.addLines(mark.points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) })
        context.stroke(
          path, with: .color(Color(nsColor: mark.color)),
          style: StrokeStyle(lineWidth: size.width * 0.009, lineCap: .round, lineJoin: .round))
      }
    }.contentShape(Rectangle()).gesture(
      DragGesture(minimumDistance: 0).onChanged { e in
        if !interaction.drawing || model.marks.isEmpty {
          model.marks.append(Mark(color: model.ink))
          interaction.drawing = true
        }
        model.marks[model.marks.count - 1].points.append(
          CGPoint(x: e.location.x / size.width, y: e.location.y / size.height))
      }.onEnded { _ in interaction.drawing = false }
    ).allowsHitTesting(model.drawing)
  }
}

private struct Tool: View {
  let icon: String, title: String, on: Bool, run: () -> Void
  @StateObject private var interaction = Interaction()
  init(_ icon: String, _ title: String, on: Bool = false, run: @escaping () -> Void) {
    self.icon = icon
    self.title = title
    self.on = on
    self.run = run
  }
  var body: some View {
    Button(action: run) {
      Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(
        on ? mint : Color.white
      )
      .frame(width: 31, height: 31).background(
        .white.opacity(interaction.hover ? 0.19 : 0), in: Circle()
      ).contentShape(Circle())
    }.buttonStyle(.plain).onHover { interaction.hover = $0 }.help(title).accessibilityLabel(title)
  }
}
extension View {
  fileprivate func capsule() -> some View {
    background(.black.opacity(0.48), in: Capsule()).overlay(
      Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.8).allowsHitTesting(false))
  }
}
