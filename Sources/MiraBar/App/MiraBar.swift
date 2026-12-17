import AVFoundation
import MirrorCore
import SwiftUI

@main enum MiraBarApp {
  @MainActor static func main() {
    let app = NSApplication.shared
    let delegate = Controller()
    app.setActivationPolicy(.accessory)
    if delegate.isolated {
      delegate.configurePanel()
    } else {
      app.delegate = delegate
    }
    withExtendedLifetime(delegate) { app.run() }
  }
}

final class MirrorPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
  override func accessibilityLabel() -> String? { "MiraBar" }
}
@MainActor final class Controller: NSObject, NSApplicationDelegate {
  let model = Mirror()
  let defaults = UserDefaults.standard
  lazy var hotKey = HotKey()
  lazy var status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  lazy var panel = MirrorPanel(
    contentRect: NSRect(x: 0, y: 0, width: 480, height: 300),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  var showingMenu = false
  var monitors = [Any]()
  var shortcutAvailable = false
  var shortcut: Int { defaults.integer(forKey: "hotkey") }
  var notch: Bool { defaults.bool(forKey: "notch") }
  var width: CGFloat { CGFloat(defaults.double(forKey: "width")) }
  var mouse: NSPoint { NSEvent.mouseLocation }
  var mouseScreen: NSScreen? {
    NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
  }
  var iconFrame: CGRect? { status.button?.window?.frame }
  var currentScreen: NSScreen? { panel.screen ?? mouseScreen }
  #if DEBUG
    var isolated: Bool { CommandLine.arguments.contains("--panel-test") }
    var testing: Bool { isolated || CommandLine.arguments.contains("--smoke-test") }
  #else
    let isolated = false
    let testing = false
  #endif

  func applicationDidFinishLaunching(_ notification: Notification) { configurePanel() }
  func configurePanel() {
    defaults.register(defaults: ["width": 480.0, "hotkey": 1])
    panel.isOpaque = false
    panel.acceptsMouseMovedEvents = true
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.isReleasedWhenClosed = false
    panel.becomesKeyOnlyIfNeeded = false
    panel.hidesOnDeactivate = false
    panel.isMovableByWindowBackground = false
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.isExcludedFromWindowsMenu = true
    panel.contentView = NSHostingView(rootView: MirrorView(model: model))
    model.dismiss = { [weak self] in self?.hide() }
    model.pin = { [weak self] in self?.togglePin() }
    model.menu = { [weak self] in self?.options(fromStatus: false) }
    model.resize = { [weak self] delta in self?.resize(delta) }
    model.showFormat = { [weak self] format in self?.change(format) }
    if !isolated, let button = status.button {
      button.image = NSImage(
        systemSymbolName: "camera.aperture", accessibilityDescription: "MiraBar")
      button.target = self
      button.action = #selector(clicked)
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    #if DEBUG
      if testing {
        smoke()
        return
      }
    #endif
    hotKey.action = { [weak self] in self?.toggle(atIcon: false) }
    shortcutAvailable = hotKey.bind(shortcut)
    updateTooltip()
    installMonitors()
    let ws = NSWorkspace.shared.notificationCenter
    for event in [
      NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
      NSWorkspace.sessionDidResignActiveNotification,
    ] {
      ws.addObserver(self, selector: #selector(sleepNow), name: event, object: nil)
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(refit), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    if !defaults.bool(forKey: "introduced")
      || AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined
    {
      show(atIcon: true)
      defaults.set(true, forKey: "introduced")
    }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !panel.isVisible { show(atIcon: true) }
    return false
  }
  func applicationWillTerminate(_ notification: Notification) {
    model.close()
    monitors.forEach(NSEvent.removeMonitor)
    NSWorkspace.shared.notificationCenter.removeObserver(self)
  }
  @objc func sleepNow() { hide() }
  @objc func refit() {
    if panel.isVisible {
      resize(0)
      model.displayChanged()
    }
  }

  func installMonitors() {
    if let g = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown],
      handler: { [weak self] e in
        self?.outside(e)
      })
    {
      monitors.append(g)
    }
    if let l = NSEvent.addLocalMonitorForEvents(
      matching: [
        .leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel, .magnify, .leftMouseDragged,
      ],
      handler: { [weak self] e in
        guard let self else { return e }
        if e.window === self.panel {
          self.model.interact()
          self.model.returnFromEffects()
        } else if e.type != .keyDown && e.type != .leftMouseDown && e.type != .rightMouseDown {
          return e
        }
        if e.type == .keyDown {
          if e.window === self.panel, self.handle(e) { return nil }
        } else if e.window !== self.panel && e.window !== self.status.button?.window {
          self.outside(e)
        }
        return e
      })
    {
      monitors.append(l)
    }
  }
  func outside(_ e: NSEvent) {
    guard !showingMenu, !model.isSaving else { return }
    if notch && e.type == .leftMouseDown, let s = mouseScreen, let cutout = notchRect(s),
      cutout.contains(mouse)
    {
      toggle(atIcon: false)
    } else if panel.isVisible && !model.pinned && !model.adjustingEffects && model.state != .still
      && !(iconFrame?.contains(mouse) ?? false) && !panel.frame.contains(mouse)
    {
      hide()
    }
  }
  func notchRect(_ screen: NSScreen) -> CGRect? {
    guard screen.safeAreaInsets.top > 0, let l = screen.auxiliaryTopLeftArea,
      let r = screen.auxiliaryTopRightArea,
      r.minX > l.maxX
    else { return nil }
    return CGRect(
      x: l.maxX, y: screen.frame.maxY - screen.safeAreaInsets.top,
      width: r.minX - l.maxX, height: screen.safeAreaInsets.top)
  }
  @objc func clicked() {
    if NSApp.currentEvent?.type == .rightMouseUp
      || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    {
      options(fromStatus: true)
    } else {
      toggle(atIcon: true)
    }
  }
  func toggle(atIcon: Bool) {
    guard !model.isSaving, !showingMenu else { return }
    if panel.isVisible { hide() } else { show(atIcon: atIcon) }
  }
  func show(atIcon: Bool) {
    let icon = atIcon ? iconFrame : nil
    guard let screen = (atIcon ? status.button?.window?.screen : nil) ?? mouseScreen else { return }
    let area = screen.visibleFrame.insetBy(dx: 8, dy: 8)
    var anchor = CGPoint(x: icon?.midX ?? area.midX, y: area.maxY)
    if defaults.bool(forKey: "remember"), let saved = defaults.string(forKey: "frame") {
      let frame = NSRectFromString(saved)
      if screen.frame.intersects(frame) { anchor = CGPoint(x: frame.midX, y: frame.maxY) }
    }
    panel.setFrame(
      Geometry.frame(top: anchor, width: width, ratio: model.format.ratio, screen: area),
      display: false)
    model.open()
    panel.makeKeyAndOrderFront(nil)
    panel.invalidateShadow()
  }
  func hide() {
    if panel.isVisible && !testing {
      defaults.set(NSStringFromRect(panel.frame), forKey: "frame")
    }
    panel.orderOut(nil)
    model.close()
    model.pinned = false
  }
  func togglePin() {
    model.pinned.toggle()
    model.message(model.pinned ? tr("已置顶", "Pinned") : tr("已取消置顶", "Unpinned"))
  }
  func change(_ f: Format) {
    guard model.state != .still, !model.snapping else { return }
    model.format = f
    if panel.isVisible { resize(0) }
  }
  func resize(_ delta: CGFloat) {
    guard let s = currentScreen else { return }
    let w = min(1080, max(360, width + delta))
    if !testing { defaults.set(Double(w), forKey: "width") }
    guard panel.isVisible else { return }
    let a = CGPoint(x: panel.frame.midX, y: panel.frame.maxY)
    panel.setFrame(
      Geometry.frame(
        top: a, width: w, ratio: model.format.ratio, screen: s.visibleFrame.insetBy(dx: 8, dy: 8)),
      display: true)
    panel.invalidateShadow()
  }
  func handle(_ e: NSEvent) -> Bool {
    guard !model.isSaving, !showingMenu else { return false }
    if e.keyCode == 53 {
      hide()
      return true
    }
    let key = e.charactersIgnoringModifiers?.lowercased() ?? ""
    if e.modifierFlags.contains(.command) {
      if key == "q" {
        NSApp.terminate(nil)
        return true
      }
      if key == "w" {
        hide()
        return true
      }
      if model.state == .still {
        switch key {
        case "s" where e.modifierFlags.contains(.shift): model.saveToPhotos()
        case "s", "c": model.export(save: key == "s")
        case "z": _ = model.marks.popLast()
        default: return false
        }
        return true
      }
      return false
    }
    switch key {
    case "p": togglePin()
    case "+", "=": resize(60)
    case "-": resize(-60)
    case "m" where model.state == .live: model.mirrored.toggle()
    case "l" where model.state == .live: model.effects()
    case "g" where model.state == .live: model.grid.toggle()
    case " " where !e.isARepeat && model.state == .live: model.snap()
    case " " where !e.isARepeat && model.state == .still: model.retake()
    default: return false
    }
    return true
  }
}
