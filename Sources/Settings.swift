import AppKit
import ServiceManagement

// An accessory app has no Edit menu to dispatch standard field-editor shortcuts.
@MainActor final class SettingsWindow: NSWindow {
  var pasteboard: NSPasteboard = .general
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
    guard flags == .command, let editor = firstResponder as? NSTextView, editor.isFieldEditor else {
      return super.performKeyEquivalent(with: event)
    }
    switch event.charactersIgnoringModifiers?.lowercased() {
    case "v":
      if let text = pasteboard.string(forType: .string) {
        editor.insertText(text.trimmed, replacementRange: editor.selectedRange())
      } else {
        NSSound.beep()
      }
    case "a": editor.selectAll(nil)
    case "c": editor.copy(nil)
    case "x": editor.cut(nil)
    default: return super.performKeyEquivalent(with: event)
    }
    return true
  }
}

@MainActor final class Settings: NSObject {
  let window = SettingsWindow(
    contentRect: NSRect(x: 0, y: 0, width: 448, height: 358), styleMask: [.titled, .closable],
    backing: .buffered, defer: false)
  let key = NSSecureTextField(), region = NSTextField()
  let offline = NSButton(
    checkboxWithTitle: "Azure 不可用或未配置时，使用 macOS 离线翻译", target: nil, action: nil)
  let info = NSTextField(wrappingLabelWithString: "")
  let access = NSButton()
  override init() {
    super.init()
    window.title = "轻译设置"
    window.subtitle =
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    window.isReleasedWhenClosed = false
    window.center()
    func put(_ v: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat = 26) {
      v.frame = NSRect(x: x, y: y, width: w, height: h)
      window.contentView!.addSubview(v)
    }
    let title = NSTextField(labelWithString: "划词翻译")
    title.font = .systemFont(ofSize: 18, weight: .semibold)
    put(title, 24, 302, 175)
    access.bezelStyle = .rounded
    access.target = self
    access.action = #selector(permission)
    put(access, 242, 300, 188, 31)
    let note = NSTextField(
      wrappingLabelWithString: "划词会将词条发往 Wiktionary，将待译文本发往 Azure。\n请只使用免费层 F0 的密钥，轻译无法核验定价层。")
    note.textColor = .secondaryLabelColor
    put(note, 24, 247, 402, 46)
    key.placeholderString = "Azure Translator API Key"
    region.placeholderString = "例如 eastasia，全球资源可留空"
    put(NSTextField(labelWithString: "密钥"), 24, 207, 68)
    put(key, 92, 210, 258)
    put(NSButton(title: "粘贴", target: self, action: #selector(pasteKey)), 352, 206, 76, 34)
    put(NSTextField(labelWithString: "区域"), 24, 169, 68)
    put(region, 92, 172, 330)
    offline.target = self
    offline.action = nil
    if #unavailable(macOS 26) {
      offline.isEnabled = false
      offline.title = "离线翻译需要 macOS 26 或更高版本"
    }
    put(offline, 22, 131, 405)
    info.font = .systemFont(ofSize: 12)
    info.textColor = .secondaryLabelColor
    put(info, 24, 69, 400, 53)
    put(NSButton(title: "测试连接", target: self, action: #selector(test)), 18, 19, 115, 35)
    let save = NSButton(title: "保存", target: self, action: #selector(saveSettings))
    save.keyEquivalent = "\r"
    put(save, 328, 19, 102, 35)
    NotificationCenter.default.addObserver(
      self, selector: #selector(refresh), name: NSApplication.didBecomeActiveNotification,
      object: nil)
  }
  @objc func refresh() {
    access.title = AXIsProcessTrusted() ? "已允许辅助功能" : "允许辅助功能…"
    access.isEnabled = !AXIsProcessTrusted()
  }
  func show(_ message: String = "") {
    refresh()
    region.stringValue = UserDefaults.standard.string(forKey: "region") ?? ""
    key.stringValue = ""
    key.placeholderString = "Azure API Key（留空保留原密钥）"
    offline.state = UserDefaults.standard.bool(forKey: "offline") ? .on : .off
    info.stringValue =
      message.isEmpty
      ? (AXIsProcessTrusted() ? "辅助功能已允许。密钥保存在本机钥匙串中。" : "在「隐私与安全性 → 辅助功能」允许轻译后，重新启动应用。")
      : message
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  @objc func pasteKey() {
    guard let text = window.pasteboard.string(forType: .string)?.trimmed, !text.isEmpty else {
      info.stringValue = "没有读到文本，请从 Azure 重新复制密钥。"
      return
    }
    window.makeFirstResponder(key)
    key.selectText(nil)
    if let editor = key.currentEditor() {
      editor.insertText(text)
    } else {
      key.stringValue = text
    }
    info.stringValue = "已粘贴密钥，请确认区域并测试连接。"
  }
  @objc func permission() {
    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    NSWorkspace.shared.open(
      URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
  }
  @objc func toggle() { UserDefaults.standard.set(offline.state == .on, forKey: "offline") }
  @objc func saveSettings() {
    do {
      if !key.stringValue.trimmed.isEmpty { try Vault.save(key.stringValue.trimmed) }
      key.stringValue = ""
      UserDefaults.standard.set(region.stringValue.trimmed.lowercased(), forKey: "region")
      toggle()
      window.close()
    } catch { info.stringValue = error.localizedDescription }
  }
  @objc func test() {
    let credential = key.stringValue.trimmed.isEmpty ? Vault.read() : key.stringValue.trimmed
    let location = region.stringValue.trimmed.lowercased()
    info.stringValue = "正在测试…"
    Task {
      do {
        if credential.isEmpty, offline.state == .on, #available(macOS 26, *) {
          info.stringValue = "离线翻译 · " + (try await Translate.offline("Translation is ready."))
        } else {
          info.stringValue =
            "Azure · "
            + (try await Translate.azure("Translation is ready.", key: credential, region: location))
        }
      } catch { info.stringValue = error.localizedDescription }
    }
  }
}
