import AVFoundation
import MirrorCore
import Photos
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class Mirror: ObservableObject {
  enum State: Equatable {
    case idle, ask, denied, starting, live, still
    case failed(String)
  }
  @Published var state = State.idle
  @Published var camera: Camera?
  @Published var format =
    Format(rawValue: UserDefaults.standard.string(forKey: "format") ?? "") ?? .wide
  {
    didSet { UserDefaults.standard.set(format.rawValue, forKey: "format") }
  }
  @Published var mirrored = !UserDefaults.standard.bool(forKey: "natural") {
    didSet { UserDefaults.standard.set(!mirrored, forKey: "natural") }
  }
  @Published var grid = false
  @Published var pinned = false
  @Published var zoom: CGFloat = 1
  @Published var photo: CGImage?
  @Published var marks = [Mark]()
  @Published var ink: NSColor = .systemYellow
  @Published var drawing = false
  @Published var level = 0.0
  @Published var meter: Meter?
  @Published var notice: String?
  @Published var snapping = false
  var dismiss: () -> Void = {}
  var menu: () -> Void = {}
  var pin: () -> Void = {}
  var resize: (CGFloat) -> Void = { _ in }
  var showFormat: (Format) -> Void = { _ in }
  var isSaving = false
  @Published private(set) var addingToPhotos = false
  @Published private(set) var controlsVisible = true
  private var lastInteraction = Date.distantPast
  private var hideWork: DispatchWorkItem?
  private var route: CameraRoute?
  private var failed = Set<String>()
  private var idleCamera: Camera?
  private var attempt = UUID()
  private var stillID = UUID()
  private var captureID = UUID()
  private var effectsUntil = Date.distantPast
  var adjustingEffects: Bool { Date() < effectsUntil }
  var quickRetake: Bool {
    get { !UserDefaults.standard.bool(forKey: "stopAfterPhoto") }
    set {
      UserDefaults.standard.set(!newValue, forKey: "stopAfterPhoto")
      if !newValue && state == .still { stopCamera() }
    }
  }
  func interact() {
    guard state == .live || state == .still else { return }
    lastInteraction = Date()
    if !controlsVisible { withAnimation(.easeOut(duration: 0.12)) { controlsVisible = true } }
    if hideWork == nil { scheduleHide(after: 2) }
  }
  private func scheduleHide(after delay: TimeInterval) {
    let item = DispatchWorkItem { [weak self] in
      guard let self else { return }
      hideWork = nil
      guard state == .live || state == .still else { return }
      let remain = 2 - Date().timeIntervalSince(lastInteraction)
      if remain > 0.01 {
        scheduleHide(after: remain)
        return
      }
      guard !NSWorkspace.shared.isVoiceOverEnabled else { return }
      withAnimation(.easeOut(duration: 0.22)) { self.controlsVisible = false }
    }
    hideWork = item
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
  }
  func effects() {
    guard state == .live else { return }
    // Allow clicks on the system popover without dismissing the mirror.
    effectsUntil = Date().addingTimeInterval(20)
    AVCaptureDevice.showSystemUserInterface(.videoEffects)
  }
  func returnFromEffects() { effectsUntil = .distantPast }
  func displayChanged() { route?.schedule() }

  var cameraID: String {
    get { UserDefaults.standard.string(forKey: "camera") ?? "" }
    set { UserDefaults.standard.set(newValue, forKey: "camera") }
  }
  private var messageID = UUID()
  private var micRequest = UUID()
  func message(_ text: String) {
    notice = text
    let id = UUID()
    messageID = id
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
      if self?.messageID == id { self?.notice = nil }
    }
  }
  func open() {
    close()
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .notDetermined: state = .ask
    case .authorized:
      if route == nil {
        route = CameraRoute()
        route?.changed = { [weak self] in self?.routeChanged() }
      }
      state = .starting
      routeChanged()
    default: state = .denied
    }
  }
  func request() {
    if state == .denied {
      privacy("Camera")
      return
    }
    AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
      DispatchQueue.main.async { if self?.state == .ask { self?.open() } }
    }
  }
  func privacy(_ kind: String) {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + kind)
    {
      NSWorkspace.shared.open(url)
    }
  }
  private func routeChanged() {
    guard state != .idle && state != .ask && state != .denied else { return }
    if state == .still {
      if let camera, !camera.device.isConnected || camera.device.isSuspended {
        stopCamera(cache: false)
      }
      return
    }
    failed.removeAll()
    choose()
  }
  private func choose(reason: String? = nil) {
    guard let device = route?.select(manual: cameraID, failed: failed) else {
      stopCamera(cache: false)
      stopMic()
      state = .failed(reason ?? tr("暂无可用摄像头，连接后会自动重试", "Waiting for a camera to connect"))
      return
    }
    if let camera,
      camera.device.uniqueID == device.uniqueID && camera.device.isConnected
        && !camera.device.isSuspended
    {
      return
    }
    if camera != nil { stopCamera(cache: false) }
    let next: Camera
    if let idleCamera, idleCamera.device.uniqueID == device.uniqueID, idleCamera.device.isConnected,
      !idleCamera.device.isSuspended
    {
      next = idleCamera
    } else {
      next = Camera(device)
    }
    idleCamera = nil
    camera = next
    state = .starting
    let ticket = UUID()
    attempt = ticket
    next.start(
      ready: { [weak self] in
        guard let self, attempt == ticket else { return }
        state = .live
        interact()
      },
      failure: { [weak self] reason in
        self?.cameraFailed(ticket, reason)
      })
    let wait: Double = device.deviceType == .continuityCamera ? 12 : 5
    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
      guard let self, state == .starting else { return }
      cameraFailed(ticket, tr("等待摄像头超时", "Camera timed out"))
    }
  }
  private func cameraFailed(_ ticket: UUID, _ reason: String) {
    guard ticket == attempt, let camera else { return }
    failed.insert(camera.device.uniqueID)
    stopCamera(cache: false)
    if state != .still { choose(reason: reason) }
  }
  private func stopCamera(cache: Bool = true) {
    attempt = UUID()
    captureID = UUID()
    snapping = false
    guard let current = camera else { return }
    current.stop()
    camera = nil
    if cache {
      idleCamera = current
      let token = attempt
      DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
        if self?.attempt == token { self?.idleCamera = nil }
      }
    } else {
      idleCamera = nil
    }
  }
  func retake() {
    guard state == .still, !isSaving else { return }
    stillID = UUID()
    if let camera, camera.device.isConnected, !camera.device.isSuspended,
      route?.select(manual: cameraID, failed: failed)?.uniqueID == camera.device.uniqueID
    {
      photo = nil
      marks.removeAll()
      drawing = false
      notice = nil
      state = .live
      interact()
    } else {
      open()
    }
  }
  private func stopMic() {
    micRequest = UUID()
    meter?.stop()
    meter = nil
    level = 0
  }
  func close() {
    stopCamera()
    stopMic()
    stillID = UUID()
    hideWork?.cancel()
    hideWork = nil
    controlsVisible = true
    returnFromEffects()
    state = .idle
    photo = nil
    marks.removeAll()
    drawing = false
    notice = nil
  }
  func toggleMic() {
    if meter != nil {
      stopMic()
      return
    }
    let request = UUID()
    micRequest = request
    AVCaptureDevice.requestAccess(for: .audio) { [weak self] allowed in
      DispatchQueue.main.async {
        guard let self, self.micRequest == request, self.state == .live else { return }
        guard allowed else {
          self.message(tr("请在系统设置中允许麦克风", "Allow microphone in System Settings"))
          self.privacy("Microphone")
          return
        }
        let new = Meter()
        do {
          try new.start(
            { [weak self, weak new] value in
              if let self, let new, self.meter === new { self.level = value }
            },
            interrupted: { [weak self, weak new] in
              if let self, let new, self.meter === new { self.stopMic() }
            })
          self.meter = new
        } catch { self.message(tr("麦克风不可用", "Microphone unavailable")) }
      }
    }
  }
  func snap() {
    guard let camera, state == .live, !snapping else { return }
    snapping = true
    let ticket = UUID()
    captureID = ticket
    camera.snap(ratio: format.ratio, zoom: zoom, mirrored: mirrored) {
      [weak self, weak camera] image in
      guard let self, let camera, self.camera === camera, self.captureID == ticket else { return }
      self.snapping = false
      guard let image else {
        self.message(tr("拍照失败", "Capture failed"))
        return
      }
      self.photo = image
      self.state = .still
      self.stopMic()
      self.returnFromEffects()
      self.interact()
      let photoID = UUID()
      self.stillID = photoID
      guard self.quickRetake else {
        self.stopCamera()
        return
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
        guard let self, self.state == .still, self.stillID == photoID else { return }
        self.stopCamera()
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self, weak camera] in
      if let self, let camera, self.camera === camera, self.snapping, self.captureID == ticket {
        self.cameraFailed(self.attempt, tr("相机无响应", "Camera not responding"))
      }
    }
  }
  private func pngData() -> Data? {
    guard let photo,
      let image = Photo.render(photo, marks: marks, circle: format == .circle),
      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else {
      message(tr("无法生成照片", "Could not create photo"))
      return nil
    }
    return png
  }
  var photosDenied: Bool {
    let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
    return status == .denied || status == .restricted
  }
  func saveToPhotos() {
    guard !addingToPhotos, !isSaving, let png = pngData() else { return }
    let id = stillID
    addingToPhotos = true
    Task { @MainActor in
      defer { addingToPhotos = false }
      let auth = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
      guard auth == .authorized || auth == .limited else {
        if id == stillID { message(tr("请在系统设置中允许添加照片", "Allow adding photos in System Settings")) }
        return
      }
      do {
        try await PHPhotoLibrary.shared().performChanges {
          let asset = PHAssetCreationRequest.forAsset()
          asset.addResource(with: .photo, data: png, options: nil)
        }
        if id == stillID { message(tr("已存入「照片」", "Added to Photos")) }
      } catch { if id == stillID { message(error.localizedDescription) } }
    }
  }
  func export(save: Bool) {
    guard !isSaving, let png = pngData() else { return }
    if save {
      isSaving = true
      defer { isSaving = false }
      let panel = NSSavePanel()
      panel.allowedContentTypes = [.png]
      let formatter = DateFormatter()
      formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
      panel.nameFieldStringValue = "MiraBar " + formatter.string(from: Date()) + ".png"
      guard panel.runModal() == .OK, let url = panel.url else { return }
      do {
        try png.write(to: url, options: .atomic)
        message(tr("已保存", "Saved"))
      } catch { message(error.localizedDescription) }
    } else {
      let board = NSPasteboard.general
      board.clearContents()
      message(board.setData(png, forType: .png) ? tr("已复制", "Copied") : tr("复制失败", "Copy failed"))
    }
  }
}
