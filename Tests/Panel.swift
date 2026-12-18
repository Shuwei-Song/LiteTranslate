import AppKit

@main struct PanelTest {
  @MainActor static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let popup = Popup()
    let point = NSPoint(x: NSScreen.main!.frame.midX, y: NSScreen.main!.frame.midY)
    precondition(popup.fontSize == 18)
    for size in Popup.sizes {
      UserDefaults.standard.setVolatileDomain(
        ["translationFontSize": size], forName: UserDefaults.argumentDomain)
      for card in [
        ResultCard(text: "译文", source: "Azure"),
        ResultCard(text: String(repeating: "长句测试，请向下滚动。", count: 180), source: "macOS 离线"),
        ResultCard(
          text: "n. 记录\nv. 记录", source: "Wiktionary", word: "record",
          senses: [
            Sense(pos: "n.", ipa: "/ˈɹɛk.ɚd/", audio: "noun.ogg", meanings: ["记录", "唱片"]),
            Sense(pos: "v.", ipa: "/ɹiˈkoɹd/", audio: "verb.ogg", meanings: ["记录", "录制"]),
          ]),
      ] {
        popup.show(card, at: point)
        let size = popup.panel.frame.size
        let scroll = popup.panel.contentView!.subviews.compactMap { $0 as? NSScrollView }.first!
        let doc = scroll.documentView!
        let labels = doc.subviews.compactMap { $0 as? NSTextField }
        precondition(labels.last?.font?.pointSize == CGFloat(popup.fontSize))
        print(popup.fontSize, size, doc.frame.size)
        precondition(size.width <= 420 && size.height <= NSScreen.main!.frame.height * 0.25)
        if card.text.count > 100 { precondition(doc.frame.height > size.height) }
        if !card.word.isEmpty {
          precondition(doc.subviews.compactMap { $0 as? NSButton }.count == 2)
        }
        popup.hide()
      }
    }
  }
}
