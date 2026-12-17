/// Pure selection rules, independent of AVFoundation and the physical lid.
public struct CameraChoice: Equatable {
  public enum Kind { case builtIn, phone, external }
  public let id: String
  public let kind: Kind
  public let usable: Bool

  public init(_ id: String, _ kind: Kind, usable: Bool = true) {
    self.id = id
    self.kind = kind
    self.usable = usable
  }

  public static func pick(
    _ devices: [Self], manual: String, preferred: String?,
    externalOnly: Bool, failed: Set<String>
  ) -> String? {
    let available = devices.filter { $0.usable && !failed.contains($0.id) }
    let external = available.filter { $0.kind != .builtIn }
    let candidates = externalOnly && !external.isEmpty ? external : available
    if let saved = candidates.first(where: { $0.id == manual }) { return saved.id }
    let internalUnavailable = externalOnly || devices.contains { $0.kind == .builtIn && !$0.usable }
    if internalUnavailable, let phone = candidates.first(where: { $0.kind == .phone }) {
      return phone.id
    }
    return candidates.first(where: { $0.id == preferred })?.id ?? candidates.first?.id
  }
}
