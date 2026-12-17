import AVFoundation
import CoreImage
import MirrorCore

/// A fully configured but stopped session can be reused. Never keep streaming after dismissal.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
  static let queue = DispatchQueue(label: "MiraBar.camera", qos: .userInitiated)
  private let frames = DispatchQueue(label: "MiraBar.frames", qos: .userInitiated)
  private let session = AVCaptureSession()
  let preview: AVCaptureVideoPreviewLayer
  let device: AVCaptureDevice
  private let output = AVCaptureVideoDataOutput()
  private static let context = CIContext()
  private var configured = false  // Camera.queue
  private var firstFrame: (() -> Void)?  // frames queue
  private var capture: ((CIImage) -> Void)?
  private var observers = [NSObjectProtocol]()
  private var runID = UUID()  // main thread

  init(_ device: AVCaptureDevice) {
    self.device = device
    preview = AVCaptureVideoPreviewLayer(session: session)
    preview.videoGravity = .resizeAspectFill
    super.init()
  }
  static func discovery() -> AVCaptureDevice.DiscoverySession {
    .init(
      deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video,
      position: .unspecified)
  }
  static func devices() -> [AVCaptureDevice] { discovery().devices }

  private func configure() throws {
    let input = try AVCaptureDeviceInput(device: device)
    session.beginConfiguration()
    defer { session.commitConfiguration() }
    guard session.canAddInput(input) else { throw CameraFailure() }
    session.addInput(input)
    if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
    output.alwaysDiscardsLateVideoFrames = true
    guard session.canAddOutput(output) else { throw CameraFailure() }
    session.addOutput(output)
    for c in [preview.connection, output.connection(with: .video)].compactMap({ $0 })
    where c.isVideoMirroringSupported {
      c.automaticallyAdjustsVideoMirroring = false
      c.isVideoMirrored = false
    }
    configured = true
  }

  func start(ready: @escaping () -> Void, failure: @escaping (String) -> Void) {
    let id = UUID()
    runID = id
    // Listen only for the current run. A late callback from a previous session
    // cannot promote an old preview or replace the current camera.
    func report(_ reason: String) {
      DispatchQueue.main.async { [weak self] in
        if self?.runID == id { failure(reason) }
      }
    }
    for name in [
      AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification,
    ] {
      observers.append(
        NotificationCenter.default.addObserver(forName: name, object: session, queue: nil) { _ in
          report(tr("摄像头连接中断", "Camera interrupted"))
        })
    }
    Self.queue.async { [self] in
      do {
        if !configured { try configure() }
        frames.sync {
          firstFrame = { [weak self] in
            DispatchQueue.main.async { [weak self] in
              if self?.runID == id { ready() }
            }
          }
        }
        output.setSampleBufferDelegate(self, queue: frames)
        session.startRunning()
        if !session.isRunning { throw CameraFailure() }
      } catch { report(error.localizedDescription) }
    }
  }
  func stop() {
    runID = UUID()
    observers.forEach(NotificationCenter.default.removeObserver)
    observers.removeAll()
    Self.queue.async { [self] in
      output.setSampleBufferDelegate(nil, queue: nil)
      session.stopRunning()
      frames.sync {
        capture = nil
        firstFrame = nil
      }
    }
  }
  func snap(ratio: CGFloat, zoom: CGFloat, mirrored: Bool, completion: @escaping (CGImage?) -> Void)
  {
    let id = runID
    frames.async { [weak self] in
      self?.capture = { [weak self] image in
        let rect = Geometry.crop(image.extent, ratio: ratio, zoom: zoom).integral
        let crop = image.cropped(to: rect)
        let oriented = mirrored ? crop.oriented(.upMirrored) : crop
        let result = Self.context.createCGImage(oriented, from: oriented.extent)
        DispatchQueue.main.async { [weak self] in
          if self?.runID == id { completion(result) }
        }
      }
    }
  }
  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard firstFrame != nil || capture != nil,
      let pixel = CMSampleBufferGetImageBuffer(sampleBuffer)
    else { return }
    firstFrame?()
    firstFrame = nil
    if let capture {
      self.capture = nil
      capture(CIImage(cvPixelBuffer: pixel))
    }
  }
  private struct CameraFailure: LocalizedError {
    var errorDescription: String? {
      tr("摄像头不可用，请检查连接", "Camera unavailable. Check the connection.")
    }
  }
}
