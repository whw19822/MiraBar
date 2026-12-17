import AppKit
import Carbon.HIToolbox

final class HotKey {
  private var key: EventHotKeyRef?
  private var handler: EventHandlerRef?
  var action: (() -> Void)?
  init() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, ptr in
        guard let ptr, let event else { return OSStatus(eventNotHandledErr) }
        var id = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
          id.signature == 0x4D49_5241
        else { return OSStatus(eventNotHandledErr) }
        Unmanaged<HotKey>.fromOpaque(ptr).takeUnretainedValue().action?()
        return noErr
      }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
  }
  func bind(_ option: Int) -> Bool {
    if let key {
      UnregisterEventHotKey(key)
      self.key = nil
    }
    guard option != 0 else { return true }
    let code = option == 2 ? kVK_ANSI_B : kVK_ANSI_M
    let flags = option == 3 ? (controlKey | optionKey) : (cmdKey | optionKey | controlKey)
    return RegisterEventHotKey(
      UInt32(code), UInt32(flags), EventHotKeyID(signature: 0x4D49_5241, id: 1),
      GetApplicationEventTarget(), 0, &key) == noErr
  }
  deinit {
    if let key { UnregisterEventHotKey(key) }
    if let handler { RemoveEventHandler(handler) }
  }
}
