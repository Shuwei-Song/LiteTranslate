import Foundation

func testText() throws {
  precondition(Selection("這是一段中文文章") == nil)
  precondition(Selection("abc一二三四五六七") != nil)
  precondition(Selection("ab一二三四五六七八") == nil)
  precondition(Selection(String(repeating: "a ", count: 2501)) == nil)
  precondition(Selection("https://example.com/hello") == nil)
  precondition(Selection("user@example.com") == nil)
  precondition(Selection("軟體記憶體網路")?.text == "软件内存网络")
  precondition(
    Selection.clean("cross-\nchain  vulnera-\nbility\n test\n\nNext")
      == "cross-chain vulnerability test\n\nNext")
  let raw = "Email user@example.org about DeFi [12] O(n²) and https://example.org/test"
  let s = Selection(raw)!
  precondition(!s.text.contains("@") && !s.text.contains("https") && s.query == nil)
  let result = try s.restore(s.text)
  precondition(result == raw)
  precondition(Selection("take advantage of")?.query != nil)
  print("Text OK")
}
try testText()
