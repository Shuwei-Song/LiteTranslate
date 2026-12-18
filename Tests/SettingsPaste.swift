import AppKit

@main struct PasteTest {
  @MainActor static func main() {
    NSApplication.shared.setActivationPolicy(.accessory)
    let settings = Settings()
    let window = settings.window
    let board = NSPasteboard.withUniqueName()
    defer {
      board.releaseGlobally()
      window.close()
    }
    window.pasteboard = board
    window.makeKeyAndOrderFront(nil)
    func shortcut(_ char: String) {
      let event = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: char,
        charactersIgnoringModifiers: char, isARepeat: false, keyCode: char == "v" ? 9 : 0)!
      precondition(window.performKeyEquivalent(with: event))
    }
    board.setString(" mock-credential\n", forType: .string)
    window.makeFirstResponder(settings.key)
    shortcut("v")
    precondition(settings.key.stringValue == "mock-credential")
    settings.pasteKey()
    precondition(settings.key.stringValue == "mock-credential")
    window.makeFirstResponder(settings.region)
    board.clearContents()
    board.setString("eastasia", forType: .string)
    shortcut("a")
    shortcut("v")
    precondition(settings.region.stringValue == "eastasia")
    print("Secure field, paste button and region OK")
  }
}
