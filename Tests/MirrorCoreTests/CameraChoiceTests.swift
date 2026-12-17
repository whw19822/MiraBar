import MirrorCore
import Testing

private let mac = CameraChoice("mac", .builtIn)
private let phone = CameraChoice("iphone", .phone)
private let webcam = CameraChoice("webcam", .external)
private func choose(
  _ list: [CameraChoice], _ manual: String = "", closed: Bool = false,
  preferred: String = "mac", failed: Set<String> = []
) -> String? {
  CameraChoice.pick(
    list, manual: manual, preferred: preferred, externalOnly: closed, failed: failed)
}
@Test func staleDefaultAfterClamshell() {
  #expect(choose([mac, webcam, phone], "mac", closed: true) == "iphone")
  #expect(choose([mac, webcam, phone], "mac") == "mac")
}
@Test func preferenceAndManualChoice() {
  #expect(choose([mac, webcam, phone], "webcam", closed: true) == "webcam")
  #expect(choose([mac, webcam, phone], preferred: "iphone") == "iphone")
}
@Test func deviceSuspendedBeforeDisplayNotification() {
  let closed = CameraChoice("mac", .builtIn, usable: false)
  #expect(choose([closed, webcam, phone], "mac") == "iphone")
  #expect(choose([closed]) == nil)
  #expect(choose([closed, phone]) == "iphone")
}
@Test func failoverAndDisconnect() {
  #expect(choose([mac, webcam, phone], closed: true, failed: ["iphone"]) == "webcam")
  #expect(choose([mac, phone], "webcam", failed: ["mac"]) == "iphone")
  #expect(choose([mac, phone], failed: ["mac", "iphone"]) == nil)
  #expect(choose([]) == nil)
}
@Test func onlyUsableDevice() {
  #expect(choose([mac], closed: true) == "mac")
  #expect(choose([mac, CameraChoice("iphone", .phone, usable: false)], "iphone") == "mac")
}
