import AVFoundation
import Accelerate
import MirrorCore

final class Meter {
  private let engine = AVAudioEngine()
  private var installed = false
  private var observer: NSObjectProtocol?
  func start(_ update: @escaping (Double) -> Void, interrupted: @escaping () -> Void) throws {
    let node = engine.inputNode
    let format = node.outputFormat(forBus: 0)
    guard format.channelCount > 0, format.sampleRate > 0 else {
      throw NSError(domain: "NoMicrophone", code: 1)
    }
    node.installTap(onBus: 0, bufferSize: 2048, format: nil) { buffer, _ in
      guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
      var rms: Float = 0
      vDSP_rmsqv(data, 1, &rms, vDSP_Length(buffer.frameLength))
      let level = Geometry.level(rms)
      DispatchQueue.main.async { update(level) }
    }
    installed = true
    try engine.start()
    observer = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange,
      object: engine, queue: .main
    ) { _ in interrupted() }
  }
  func stop() {
    if let observer {
      NotificationCenter.default.removeObserver(observer)
      self.observer = nil
    }
    if installed {
      engine.inputNode.removeTap(onBus: 0)
      installed = false
    }
    engine.stop()
  }
  deinit { stop() }
}
