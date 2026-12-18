import AppKit
import ServiceManagement

@MainActor final class Agent: NSObject, NSApplicationDelegate, NSMenuDelegate {
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let popup = Popup()
  lazy var settings = Settings()
  let prefs = UserDefaults.standard
  var excluded: [String: String] {
    get {
      prefs.dictionary(forKey: "excluded") as? [String: String] ?? [
        "com.microsoft.VSCode": "Visual Studio Code"
      ]
    }
    set { prefs.set(newValue, forKey: "excluded") }
  }
  var enabled: Bool { !prefs.bool(forKey: "paused") }
  var monitors = [Any]()
  var request: Task<Void, Never>?
  var start: NSPoint?
  var activePID: pid_t?
  var provider = "尚未翻译"
  func applicationDidFinishLaunching(_ notification: Notification) {
    let menu = NSMenu()
    menu.delegate = self
    status.menu = menu
    icon()
    if !prefs.bool(forKey: "loginConfigured") {
      prefs.set(true, forKey: "loginConfigured")
      do {
        let service = SMAppService.mainApp
        if service.status == .notRegistered || service.status == .notFound {
          try service.register()
        }
        settings.show(service.status == .enabled ? "" : "登录启动尚未生效，请通过菜单栏检查系统登录项。")
      } catch { settings.show("未能注册登录项：" + error.localizedDescription) }
    } else if !AXIsProcessTrusted() {
      settings.show()
    }
    if let m = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .leftMouseUp, .rightMouseDown, .keyDown],
      handler: { [weak self] event in self?.event(event) })
    {
      monitors.append(m)
    }
    if let m = NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDown, .keyDown],
      handler: { [weak self] event in
        if event.window !== self?.popup.panel
          && (event.type == .leftMouseDown || event.keyCode == 53)
        {
          self?.dismiss()
        }
        return event
      })
    {
      monitors.append(m)
    }
  }
  func dismiss() {
    request?.cancel()
    request = nil
    popup.hide()
  }
  func event(_ e: NSEvent) {
    if e.type == .keyDown {
      if e.keyCode == 53 { dismiss() }
      return
    }
    let p = NSEvent.mouseLocation
    if popup.panel.isVisible && popup.panel.frame.contains(p) { return }
    let app = NSWorkspace.shared.frontmostApplication
    if e.type != .leftMouseUp {
      dismiss()
      start = e.type == .leftMouseDown ? p : nil
      activePID = app?.processIdentifier
      return
    }
    defer { start = nil }
    guard enabled, let start, let app, let id = app.bundleIdentifier,
      activePID == app.processIdentifier, excluded[id] == nil,
      e.clickCount >= 2 || hypot(start.x - p.x, start.y - p.y) >= 4
    else { return }
    request = Task {
      do {
        try await Task.sleep(for: .milliseconds(200))
        guard let text = await SelectionReader.read(pid: app.processIdentifier), !Task.isCancelled,
          let input = Selection(text), app.isActive
        else { return }
        let result = try await ResultCard.resolve(input)
        guard !Task.isCancelled, app.isActive else { return }
        provider = result.source
        popup.show(result, at: p)
      } catch {
        guard !Task.isCancelled, app.isActive else { return }
        provider = "翻译不可用"
        popup.show(ResultCard(text: error.localizedDescription, source: "轻译"), at: p)
      }
    }
  }
  func icon() {
    let image = NSImage(size: NSSize(width: 23, height: 19), flipped: false) {
      [paused = !enabled] rect in
      let attr: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.black,
      ]
      ("文" as NSString).draw(at: NSPoint(x: 0, y: 3), withAttributes: attr)
      ("A" as NSString).draw(at: NSPoint(x: 13, y: -1), withAttributes: attr)
      if paused {
        let slash = NSBezierPath()
        slash.move(to: NSPoint(x: 3, y: 18))
        slash.line(to: NSPoint(x: 20, y: 1))
        slash.lineCapStyle = .round
        slash.lineWidth = 3.8
        NSGraphicsContext.current?.compositingOperation = .clear
        slash.stroke()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        NSColor.black.setStroke()
        slash.lineWidth = 1.6
        slash.stroke()
      }
      return true
    }
    image.isTemplate = true
    status.button?.image = image
    status.button?.toolTip = enabled ? "轻译" : "轻译已暂停"
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    @discardableResult func item(_ title: String, _ action: Selector?, _ checked: Bool = false)
      -> NSMenuItem
    {
      let it = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      it.target = self
      it.state = checked ? .on : .off
      return it
    }
    item("启用划词翻译", #selector(toggle), enabled)
    item("登录时自动启动", #selector(login), SMAppService.mainApp.status == .enabled)
    item("最近使用 · " + provider, nil)
    menu.addItem(.separator())
    let current = NSWorkspace.shared.frontmostApplication
    let id = current?.bundleIdentifier
    let valid = id != nil && id != Bundle.main.bundleIdentifier && excluded[id!] == nil
    item(
      "排除当前应用" + (valid ? " · " + (current?.localizedName ?? "") : ""),
      valid ? #selector(exclude(_:)) : nil
    ).representedObject = current
    let sub = NSMenu()
    for (id, name) in excluded.sorted(by: { $0.value < $1.value }) {
      let entry = sub.addItem(withTitle: name, action: #selector(allow(_:)), keyEquivalent: "")
      entry.target = self
      entry.state = .on
      entry.representedObject = id
    }
    if sub.items.isEmpty { sub.addItem(withTitle: "无", action: nil, keyEquivalent: "") }
    item("已排除的应用", nil).submenu = sub
    menu.addItem(.separator())
    let sizes = NSMenu()
    for size in Popup.sizes {
      let option = sizes.addItem(
        withTitle: "\(size) pt", action: #selector(changeSize(_:)), keyEquivalent: "")
      option.tag = size
      option.target = self
      option.state = popup.fontSize == size ? .on : .off
    }
    item("译文字号", nil).submenu = sizes
    item("设置…", #selector(configure)).keyEquivalent = ","
    item("退出轻译", #selector(quit)).keyEquivalent = "q"
  }
  @objc func changeSize(_ item: NSMenuItem) {
    prefs.set(item.tag, forKey: "translationFontSize")
  }
  @objc func exclude(_ item: NSMenuItem) {
    if let app = item.representedObject as? NSRunningApplication, let id = app.bundleIdentifier {
      excluded[id] = app.localizedName ?? id
    }
  }
  @objc func allow(_ item: NSMenuItem) {
    if let id = item.representedObject as? String { excluded.removeValue(forKey: id) }
  }
  @objc func configure() { settings.show() }
  @objc func toggle() {
    prefs.set(enabled, forKey: "paused")
    dismiss()
    icon()
  }
  @objc func quit() { NSApp.terminate(nil) }
  @objc func login() {
    do {
      switch SMAppService.mainApp.status {
      case .enabled: try SMAppService.mainApp.unregister()
      case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
      default: try SMAppService.mainApp.register()
      }
    } catch { settings.show(error.localizedDescription) }
  }
}
MainActor.assumeIsolated {
  let app = NSApplication.shared
  let agent = Agent()
  app.setActivationPolicy(.accessory)
  app.delegate = agent
  withExtendedLifetime(agent) { app.run() }
}
