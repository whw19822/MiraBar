import AVFoundation
import AppKit
import MirrorCore
import ServiceManagement

@MainActor private final class ActionItem: NSMenuItem {
  let run: () -> Void
  init(_ title: String, check: Bool?, run: @escaping () -> Void) {
    self.run = run
    super.init(title: title, action: #selector(invoke), keyEquivalent: "")
    target = self
    if check == true { state = .on }
  }
  required init(coder: NSCoder) { fatalError() }
  @objc func invoke() { run() }
}
@MainActor extension NSMenu {
  fileprivate func add(_ label: String, check: Bool? = nil, _ action: @escaping () -> Void) {
    addItem(ActionItem(label, check: check, run: action))
  }
  fileprivate func sub(_ label: String) -> NSMenu {
    let item = NSMenuItem(title: label, action: nil, keyEquivalent: "")
    let sub = NSMenu(title: label)
    item.submenu = sub
    addItem(item)
    return sub
  }
}
extension Controller {
  private var shortcuts: [String] { [tr("关闭", "Off"), "⌃⌥⌘M", "⌃⌥⌘B", "⌃⌥M"] }
  func updateTooltip() {
    let text =
      shortcutAvailable && shortcuts.indices.contains(shortcut) && shortcut > 0
      ? "  " + shortcuts[shortcut] : ""
    status.button?.toolTip = "MiraBar" + text + tr(" · 右键打开菜单", " · Right-click for options")
  }
  func options(fromStatus: Bool) {
    let m = NSMenu()
    if fromStatus {
      m.add(panel.isVisible ? tr("关闭镜子", "Close mirror") : tr("打开镜子", "Open mirror")) { [self] in
        if panel.isVisible { hide() } else { show(atIcon: true) }
      }
    }
    if panel.isVisible {
      m.add(tr("始终置顶", "Keep on top"), check: model.pinned) { [self] in togglePin() }
    }
    if model.state != .still {
      let devices = m.sub(tr("摄像头", "Camera"))
      func select(_ id: String) {
        self.model.cameraID = id
        if self.panel.isVisible && self.model.state != .still { self.model.open() }
      }
      devices.add(tr("自动选择", "Automatic"), check: model.cameraID.isEmpty) { select("") }
      for d in Camera.devices() {
        devices.add(d.localizedName, check: model.cameraID == d.uniqueID) { select(d.uniqueID) }
      }
      let shape = m.sub(tr("镜面形状", "Shape"))
      for (f, label) in [
        (Format.wide, tr("宽屏", "Wide")), (.square, tr("方形", "Square")),
        (.circle, tr("圆形", "Circle")),
      ] {
        shape.add(label, check: model.format == f) { [self] in change(f) }
      }
      m.add(tr("左右镜像", "Flip horizontally"), check: model.mirrored) { [self] in
        model.mirrored.toggle()
      }
      if model.state == .live {
        m.add(tr("边缘光与视频效果…", "Edge Light & video effects…")) { [self] in
          DispatchQueue.main.async { self.model.effects() }
        }
        m.add(tr("测试麦克风", "Check microphone"), check: model.meter != nil) { [self] in
          model.toggleMic()
        }
      }
    }
    if model.state == .still {
      m.add(tr("存入「照片」", "Add to Photos")) { [self] in model.saveToPhotos() }
      if model.photosDenied {
        m.add(tr("打开照片权限设置…", "Photos permissions…")) { [self] in model.privacy("Photos") }
      }
    }
    m.add(tr("快速重拍（保留镜头 8 秒）", "Quick retake (keep camera on for 8s)"), check: model.quickRetake) {
      [self] in model.quickRetake.toggle()
    }
    let sizes = m.sub(tr("镜面大小", "Size"))
    for w in [360, 480, 640, 800, 960] {
      sizes.add("\(w) pt", check: width == CGFloat(w)) { [self] in resize(CGFloat(w) - width) }
    }
    m.add(tr("记住窗口位置", "Remember position"), check: defaults.bool(forKey: "remember")) { [self] in
      defaults.set(!defaults.bool(forKey: "remember"), forKey: "remember")
    }
    m.addItem(.separator())
    let keys = m.sub(
      tr("全局快捷键", "Global shortcut") + (shortcutAvailable ? "" : tr("（冲突）", " (unavailable)")))
    for (i, key) in shortcuts.enumerated() {
      keys.add(key, check: i == shortcut && shortcutAvailable) { [self] in
        if hotKey.bind(i) {
          defaults.set(i, forKey: "hotkey")
          shortcutAvailable = true
        } else {
          shortcutAvailable = hotKey.bind(shortcut)
          alert(tr("快捷键已被占用，请选另一个。", "Could not register this shortcut. Choose another."))
        }
        updateTooltip()
      }
    }
    if NSScreen.screens.contains(where: { notchRect($0) != nil }) {
      m.add(tr("点按刘海唤起", "Click notch to toggle"), check: notch) { [self] in
        defaults.set(!notch, forKey: "notch")
      }
    }
    let language = m.sub("语言 / Language")
    for (value, title) in [("zh", "简体中文"), ("en", "English"), ("auto", tr("跟随系统", "System"))] {
      language.add(title, check: Language.preference == value) { [self] in
        Language.preference = value
        model.objectWillChange.send()
        updateTooltip()
      }
    }
    let login = SMAppService.mainApp
    m.add(tr("登录时启动", "Launch at login"), check: login.status == .enabled) { [self] in
      do {
        switch login.status {
        case .enabled: try login.unregister()
        case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
        default:
          try login.register()
          if login.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
      } catch { alert(error.localizedDescription) }
    }
    m.addItem(.separator())
    m.add(tr("操作指南", "Quick guide")) { [self] in
      alert(
        tr(
          "拖动镜面移动窗口。滚动或捏合缩放，按住 ⌥ 滚动调整窗口大小。\n\n空格  拍照或重拍     P  置顶\nM  镜像     G  构图线     Esc  收起\n⌘C  复制     ⌘S  保存     ⌘Z  撤销标注\n\nL  视频效果    ⇧⌘S  存入「照片」\n\n右键菜单栏图标可更改设置。",
          "Drag to move. Scroll or pinch to zoom. Option-scroll to resize.\n\nSpace  Take or retake     P  Pin\nM  Mirror     G  Grid     Esc  Close\n⌘C  Copy     ⌘S  Save     ⌘Z  Undo mark\n\nL  Video effects    ⇧⌘S  Add to Photos\n\nRight-click the menu bar icon for settings."
        ))
    }
    m.add(tr("退出 MiraBar", "Quit MiraBar")) { NSApp.terminate(nil) }
    showingMenu = true
    defer {
      showingMenu = false
      model.interact()
    }
    if fromStatus, let b = status.button {
      m.popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.minY - 4), in: b)
    } else {
      let anchor = NSPoint(x: panel.frame.maxX - 36, y: panel.frame.maxY - 44)
      m.popUp(positioning: nil, at: anchor, in: nil)
    }
  }
  private func alert(_ text: String) {
    let dialog = NSAlert()
    dialog.messageText = "MiraBar"
    dialog.informativeText = text
    dialog.runModal()
  }
}
