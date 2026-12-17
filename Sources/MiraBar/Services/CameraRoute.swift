import AVFoundation
import AppKit
import MirrorCore

/// Observations are installed after permission is granted. A delayed phone connection
/// must still be noticed even if no camera was available when the panel opened.
final class CameraRoute: NSObject {
  private let discovery = Camera.discovery()
  private var devicesObservation: NSKeyValueObservation?
  private var suspension = [NSKeyValueObservation]()
  var changed: (() -> Void)?
  private var refresh: DispatchWorkItem?

  override init() {
    super.init()
    devicesObservation = discovery.observe(\.devices, options: [.new]) { [weak self] _, _ in
      DispatchQueue.main.async {
        self?.watchSuspension()
        self?.schedule()
      }
    }
    watchSuspension()
    (AVCaptureDevice.self as AnyObject).addObserver(
      self, forKeyPath: "systemPreferredCamera",
      options: NSKeyValueObservingOptions.new, context: nil as UnsafeMutableRawPointer?)
  }
  override func observeValue(
    forKeyPath keyPath: String?, of object: Any?,
    change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?
  ) {
    if keyPath == "systemPreferredCamera" {
      DispatchQueue.main.async { [weak self] in self?.schedule() }
    } else {
      super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
    }
  }
  deinit {
    refresh?.cancel()
    (AVCaptureDevice.self as AnyObject).removeObserver(self, forKeyPath: "systemPreferredCamera")
  }
  private func watchSuspension() {
    suspension = discovery.devices.map { device in
      device.observe(\.isSuspended) { [weak self] _, _ in
        DispatchQueue.main.async { self?.schedule() }
      }
    }
  }
  func schedule() {
    refresh?.cancel()
    let work = DispatchWorkItem { [weak self] in self?.changed?() }
    refresh = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
  }

  @MainActor func select(manual: String, failed: Set<String>) -> AVCaptureDevice? {
    let screens = NSScreen.screens.compactMap {
      ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
    let externalOnly = !screens.isEmpty && !screens.contains { CGDisplayIsBuiltin($0) != 0 }
    let devices = discovery.devices
    let choices = devices.map { d -> CameraChoice in
      let type: CameraChoice.Kind =
        d.deviceType == .continuityCamera
        ? .phone : d.deviceType == .builtInWideAngleCamera ? .builtIn : .external
      return CameraChoice(d.uniqueID, type, usable: d.isConnected && !d.isSuspended)
    }
    let id = CameraChoice.pick(
      choices, manual: manual, preferred: AVCaptureDevice.systemPreferredCamera?.uniqueID,
      externalOnly: externalOnly, failed: failed)
    return devices.first { $0.uniqueID == id }
  }
}
