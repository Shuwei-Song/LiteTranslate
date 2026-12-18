import AVFoundation
import AppKit

final class TopView: NSView { override var isFlipped: Bool { true } }
@MainActor final class Popup: NSObject {
  let panel = NSPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  static let sizes = [15, 18, 20, 22]
  var fontSize: Int {
    let saved = UserDefaults.standard.integer(forKey: "translationFontSize")
    return Self.sizes.contains(saved) ? saved : 18
  }
  var card = ResultCard(text: "", source: "")
  var player: AVAudioPlayer?
  var speech: AVSpeechSynthesizer?
  var playing: Task<Void, Never>?
  override init() {
    super.init()
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.level = .popUpMenu
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
  }
  func hide() {
    playing?.cancel()
    player?.stop()
    if panel.isVisible && !card.word.isEmpty { speech?.stopSpeaking(at: .immediate) }
    if panel.isVisible {
      panel.orderOut(nil)
      panel.contentView = nil
      card = ResultCard(text: "", source: "")
    }
  }
  func show(_ value: ResultCard, at p: NSPoint) {
    card = value
    let body = CGFloat(fontSize)
    let screen = (NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main!)
    let area = screen.visibleFrame.insetBy(dx: 8, dy: 8)
    let width = min(
      420,
      max(
        value.word.isEmpty ? 188 : 278,
        ceil(
          (value.text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: body)])
            .width) + 42))
    let doc = TopView()
    var y: CGFloat = 0
    func line(
      _ text: String, _ size: CGFloat, _ bold: Bool = false, _ color: NSColor = .labelColor,
      _ reserve: CGFloat = 0
    ) {
      let label = NSTextField(wrappingLabelWithString: text)
      label.font = .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
      label.textColor = color
      let w = width - 34 - reserve
      let h =
        ceil(label.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: w, height: 100000)).height)
        + 3
      label.frame = NSRect(x: 14, y: y, width: w, height: h)
      doc.addSubview(label)
      y += h + 3
    }
    if value.word.isEmpty {
      line(value.text, body)
    } else {
      line(value.word, body + 4, true)
      let variants = Set(value.senses.map(\.ipa))
      var seen = Set<String>()
      for (index, row) in value.senses.enumerated() {
        if seen.insert(row.ipa).inserted {
          let top = y
          line(row.ipa.isEmpty ? "美式" : "美  " + row.ipa, body - 1, false, .secondaryLabelColor, 40)
          if !row.audio.isEmpty || variants.count == 1 {
            let play = NSButton(
              image: NSImage(
                systemSymbolName: "speaker.wave.2", accessibilityDescription: "播放美式发音")!,
              target: self, action: #selector(sound(_:)))
            play.isBordered = false
            play.tag = index
            play.contentTintColor = .controlAccentColor
            play.toolTip = row.audio.isEmpty ? "合成发音" : "播放美式录音"
            play.frame = NSRect(x: width - 54, y: top - 2, width: 30, height: 24)
            doc.addSubview(play)
          }
        }
        line(row.label, body)
      }
      if value.text.components(separatedBy: "\n").count > value.senses.count {
        line(value.text.components(separatedBy: "\n").last!, body)
      }
    }
    doc.frame.size = NSSize(width: width, height: y)
    let height = min(floor(screen.frame.height * 0.25), y + 48)
    let effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
    effect.material = .popover
    effect.state = .active
    effect.wantsLayer = true
    // The behind-window blur is composited separately from the view's content layer.
    let radius: CGFloat = 14
    effect.blendingMode = .behindWindow
    effect.maskImage = NSImage(size: effect.bounds.size, flipped: false) { bounds in
      NSColor.black.setFill()
      NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
      return true
    }
    effect.layer?.cornerRadius = radius
    effect.layer?.masksToBounds = true
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 9, width: width, height: height - 48))
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.scrollerStyle = .overlay
    scroll.autohidesScrollers = true
    scroll.documentView = doc
    effect.addSubview(scroll)
    let source = NSButton(title: value.source, target: self, action: #selector(openSource))
    source.isBordered = false
    source.font = .systemFont(ofSize: 11, weight: .medium)
    source.contentTintColor = .secondaryLabelColor
    source.alignment = .left
    source.frame = NSRect(x: 15, y: height - 31, width: width - 59, height: 23)
    effect.addSubview(source)
    let copy = NSButton(
      image: NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "复制译文")!,
      target: self, action: #selector(copyText(_:)))
    copy.isBordered = false
    copy.frame = NSRect(x: width - 42, y: height - 32, width: 30, height: 24)
    copy.toolTip = "复制译文"
    effect.addSubview(copy)
    let x = max(area.minX, min(p.x + 8, area.maxX - width))
    let originY =
      p.y - height - 14 >= area.minY ? p.y - height - 14 : min(area.maxY - height, p.y + 18)
    panel.setFrame(NSRect(x: x, y: originY, width: width, height: height), display: false)
    panel.contentView = effect
    panel.invalidateShadow()
    panel.orderFrontRegardless()
  }
  @objc func openSource() {
    if !card.word.isEmpty { NSWorkspace.shared.open(Wiki.page(card.word)) }
  }
  @objc func copyText(_ sender: NSButton) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(card.text, forType: .string)
    sender.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: "已复制")
  }
  @objc func sound(_ sender: NSButton) {
    let row = card.senses[sender.tag]
    let word = card.word
    playing?.cancel()
    player?.stop()
    speech?.stopSpeaking(at: .immediate)
    playing = Task {
      if !row.audio.isEmpty,
        let data = try? await Wiki.recording(row.audio, cache: !word.contains(" ")),
        !Task.isCancelled, let audio = try? AVAudioPlayer(data: data)
      {
        player = audio
        if audio.play() { return }
      }
      guard !Task.isCancelled else { return }
      if Set(card.senses.map(\.ipa)).count == 1 {
        let utterance = AVSpeechUtterance(string: word)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        if speech == nil { speech = AVSpeechSynthesizer() }
        speech?.speak(utterance)
      } else {
        sender.isHidden = true
      }
    }
  }
}
