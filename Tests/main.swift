import Foundation

func testText() throws {
  precondition(Selection("這是一段中文文章") == nil)
  precondition(Selection("abc一二三四五六七") == nil)
  precondition(Selection("English sentence中") == nil)
  precondition(Selection("軟體記憶體網路\nA") == nil)
  precondition(Selection("軟體記憶體網路 https://example.org") == nil)
  precondition(Selection("English，123。") != nil)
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
  precondition(Selection("api_key=example-test-value") == nil)
  precondition(
    Selection("Use this token: example-test-value now")?.text.contains("example-test-value")
      == false)
  precondition(Selection("one two three four five six")?.query == nil)
  precondition(Selection("A short paragraph.\n\nAnother one.")?.text.contains("\n\n") == true)
  precondition(Selection("纯简体中文") == nil)
  precondition((try? s.restore("lost markers")) == nil)
  print("Text OK")
}
try testText()

let example = """
  ==English==
  ===Pronunciation===
  * {{IPA|en|/test/|a=US}}
  ===Noun===
  *: Mandarin: {{t+|cmn|測試}}
  ==French==
  ===Verb===
  """
let entry = Wiki.parse(example)
precondition(entry.count == 1 && entry[0].meanings == ["测试"] && entry[0].ipa == "/test/")
print("Dictionary OK")
if CommandLine.arguments.contains("--live") {
  for word in ["record", "went", "studies", "running", "take advantage of"] {
    let rows = await Wiki.lookup(word)
    print(word, rows.map { [$0.label, $0.ipa, $0.audio] })
    if word == "record" {
      for file in Set(rows.map(\.audio)).filter({ !$0.isEmpty }) {
        print(file, try await Wiki.recording(file, cache: false).count)
      }
    }
  }
  if #available(macOS 26, *) {
    do { print(try await Translate.offline("The network is available.")) } catch { print(error) }
  }
}
