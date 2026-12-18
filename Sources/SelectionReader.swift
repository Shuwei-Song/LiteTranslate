import AppKit
import Carbon.HIToolbox

@MainActor enum SelectionReader {
  static func read(pid: pid_t) async -> String? {
    guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
      NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
    else { return nil }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.12)
    var value: CFTypeRef?
    if AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &value)
      == .success,
      let value, CFGetTypeID(value) == AXUIElementGetTypeID()
    {
      let element = value as! AXUIElement
      AXUIElementSetMessagingTimeout(element, 0.12)
      var subrole: CFTypeRef?
      var selection: CFTypeRef?
      AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
      guard subrole as? String != kAXSecureTextFieldSubrole else { return nil }
      AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selection)
      if let text = selection as? String, !text.isEmpty { return text }
    }
    return await copyFallback(pid)
  }
  static func copyFallback(_ pid: pid_t) async -> String? {
    let board = NSPasteboard.general
    let start = NSPasteboard.general.changeCount
    var saved = [NSPasteboardItem]()
    var size = 0
    guard let items = board.pasteboardItems else { return nil }
    for item in items {
      let clone = NSPasteboardItem()
      for type in item.types {
        guard !type.rawValue.contains("Concealed"), !type.rawValue.contains("Transient"),
          !type.rawValue.contains("promise"), let data = item.data(forType: type)
        else { return nil }
        size += data.count
        guard size <= 8_000_000, clone.setData(data, forType: type) else { return nil }
      }
      saved.append(clone)
    }
    guard !Task.isCancelled, board.changeCount == start, !IsSecureEventInputEnabled(),
      NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
      let down = CGEvent(
        keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: true),
      let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: false)
    else { return nil }
    for event in [down, up] {
      event.flags = .maskCommand
      event.postToPid(pid)
    }
    // Even a cancelled request must wait for the copy event and restore the pasteboard.
    return await Task { @MainActor in
      for _ in 0..<20 {
        try? await Task.sleep(for: .milliseconds(10))
        let version = board.changeCount
        guard version != start else { continue }
        guard version == start + 1,
          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        else { return nil }
        let text = board.string(forType: .string)
        guard board.changeCount == version else { return nil }
        board.clearContents()
        if !saved.isEmpty { board.writeObjects(saved) }
        return text
      }
      return nil
    }.value
  }
}
