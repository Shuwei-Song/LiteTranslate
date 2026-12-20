import Foundation

extension String {
  func sub(_ pattern: String, _ replacement: String) -> String {
    replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
  }
  func groups(_ pattern: String) -> [[String]] {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    return regex.matches(in: self, range: NSRange(startIndex..., in: self)).map { match in
      (0..<match.numberOfRanges).map { i in
        Range(match.range(at: i), in: self).map { String(self[$0]) } ?? ""
      }
    }
  }
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  var simplified: String {
    applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? self
  }
}

enum Chinese {
  static let phrases: [Character: [(String, String)]] = {
    let url =
      Bundle.main.url(forResource: "TWPhrasesRev", withExtension: "txt")
      ?? URL(fileURLWithPath: "Resources/TWPhrasesRev.txt")
    var entries = [(String, String)]()
    for row in ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n") {
      let pair = row.split(separator: "\t")
      if !row.hasPrefix("#"), pair.count == 2, let value = pair[1].split(separator: " ").first {
        entries.append((String(pair[0]), String(value)))
      }
    }
    return Dictionary(grouping: entries.sorted { $0.0.count > $1.0.count }, by: { $0.0.first! })
  }()
  static func convert(_ input: String) -> String {
    var rest = input[...]
    var result = ""
    while let first = rest.first {
      if let pair = phrases[first]?.first(where: { rest.hasPrefix($0.0) }) {
        result += pair.1
        rest = rest.dropFirst(pair.0.count)
      } else {
        result.append(rest.removeFirst())
      }
    }
    return result.simplified
  }
}

struct Selection {
  let text: String
  let query: String?
  let local: Bool
  let tokens: [String]
  static let privatePattern =
    #"(?i)(?:(?:https?|ftp)://|www\.)[^\s<>，。]+|[\w.+%-]+@[\w.-]+\.[a-z]{2,}|\b(?:[a-z0-9-]+\.)+[a-z]{2,}(?:/[^\s，。]*)?|(?:bearer\s+|(?:api[_ -]?key|password|secret|token)\s*[:=]\s*)[^\s,;，。]+|(?:sk-|gh[pousr]_|github_pat_|AKIA|eyJ)[\w.-]{6,}|[a-z0-9_+/=-]{24,}"#
  static let technical =
    #"\$[^$\n]+\$|\\\(.*?\\\)|\[[\d, –—-]+\]|[OoΘΩ]\([^()\n]+\)|\b[A-Za-z]\s*[=<>≤≥≈]\s*[-+*/\w.²³^()]+|\b(?:DeFi|Web3|Ethereum|Bitcoin|Solidity|[A-Z]{2,}[0-9]*s?)\b"#

  static func clean(_ input: String) -> String {
    var s = input.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(
      of: "\r", with: "\n")
    s = s.sub("\u{ad}\\s*", "").sub(#"[ \t\u00a0]+"#, " ")
    for m in s.groups(#"([A-Za-z]+)- *\n *([a-z]+)"#) {
      let preserve = [
        "cross", "state", "well", "non", "real", "self", "high", "low", "multi", "on", "off", "pre",
        "post",
      ].contains(m[1].lowercased())
      s = s.replacingOccurrences(of: m[0], with: m[1] + (preserve ? "-" : "") + m[2])
    }
    return s.sub(#" *\n *"#, "\n").sub(#"\n{2,}"#, "\n\n")
      .sub(#"(?<!\n)\n(?!\n)"#, " ").trimmed
  }

  init?(_ raw: String) {
    guard !raw.isEmpty, raw.count <= 5000 else { return nil }
    if raw.contains(where: { $0.isASCII && $0.isLetter }),
      raw.range(of: #"\p{Unified_Ideograph}"#, options: .regularExpression) != nil
    { return nil }
    var source = Self.clean(raw)
    guard !source.contains("⟦") else { return nil }
    var saved = [String]()
    func protect(_ pattern: String) {
      for match in source.groups(pattern).reversed() {
        guard let range = source.range(of: match[0], options: .backwards) else { continue }
        source.replaceSubrange(range, with: "⟦\(saved.count)⟧")
        saved.append(match[0])
      }
    }
    protect(Self.privatePattern)
    let letters = source.filter(\.isLetter)
    let english = letters.filter(\.isASCII).count
    let changed = zip(letters, letters.simplified).filter { $0 != $1 }.count
    guard !letters.isEmpty, (english + changed) * 10 >= letters.count * 3 else { return nil }
    let phrase =
      source.range(
        of: #"^[A-Za-z]+(?:['’-][A-Za-z]+)*(?: [A-Za-z]+(?:['’-][A-Za-z]+)*){0,4}$"#,
        options: .regularExpression) != nil
    query = phrase ? source : nil
    protect(Self.technical)
    local = !source.contains { $0.isASCII && $0.isLetter } && !phrase
    text = Chinese.convert(source)
    tokens = saved
  }

  func restore(_ value: String) throws -> String {
    var result = value
    for (i, token) in tokens.enumerated() {
      let marker = "⟦\(i)⟧"
      guard result.components(separatedBy: marker).count == 2 else { throw Failure("译文无法还原受保护内容") }
      result = result.replacingOccurrences(of: marker, with: token)
    }
    return result
  }
}
struct Failure: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}
