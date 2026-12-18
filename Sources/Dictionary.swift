import CryptoKit
import Foundation

struct Sense: Codable {
  var pos: String
  var ipa: String
  var audio: String
  var meanings: [String] = []
  var root = ""
  var form = ""
  var label: String {
    pos + "  " + (root.isEmpty ? "" : root + " 的" + form + "  ") + meanings.joined(separator: "、")
  }
}
enum Wiki {
  static let parts = [
    "Noun": "n.", "Verb": "v.", "Adjective": "adj.", "Adverb": "adv.", "Preposition": "prep.",
    "Pronoun": "pron.", "Conjunction": "conj.", "Interjection": "interj.", "Phrase": "短语",
    "Idiom": "习语", "Proper noun": "专名", "Determiner": "限定词", "Article": "冠词", "Proverb": "谚语",
  ]
  static func parse(_ raw: String) -> [Sense] {
    var result = [Sense]()
    var english = false
    var ipa = ""
    var audio = ""
    var pronunciation = false
    var active = false
    for piece in raw.split(separator: "\n") {
      let line = String(piece).trimmed
      if line.hasPrefix("=="), !line.hasPrefix("===") {
        if english { break }
        english = line == "==English=="
      }
      guard english else { continue }
      if line.hasPrefix("===") {
        let title = line.trimmingCharacters(in: CharacterSet(charactersIn: "= "))
        pronunciation = title.hasPrefix("Pronunciation")
        if pronunciation {
          ipa = ""
          audio = ""
          active = false
        }
        if title.hasPrefix("Etymology") { active = false }
        if let pos = parts[title] {
          result.append(Sense(pos: pos, ipa: ipa, audio: audio))
          active = true
        }
        continue
      }
      if pronunciation {
        let us =
          line.range(
            of: #"(?i)\b(US|GA|GenAm|General American|American)\b"#, options: .regularExpression)
          != nil
        if us || (!line.contains("a=") && !line.contains("{{a|") && ipa.isEmpty) {
          if let match = line.groups(#"\{\{IPA\|en\|(/[^/]+/)"#).first { ipa = match[1] }
        }
        if let match = line.groups(#"(?i)\{\{audio\|en\|([^|}]+\.ogg)"#).first,
          us || match[1].lowercased().hasPrefix("en-us-")
        {
          audio = match[1]
          if let exact = line.groups(#"IPA=(/[^/]+/)"#).first { ipa = exact[1] }
        }
      }
      guard active else { continue }
      let i = result.count - 1
      if line.contains("|cmn|"), line.hasPrefix("*") {
        for match in line.groups(#"\{\{t[^|{}]*\|cmn\|([^|{}]+)"#) {
          let definition = match[1].sub(#"[\[\]]"#, "").simplified
          if definition.count <= 24 && !result[i].meanings.contains(definition)
            && result[i].meanings.count < 5
          {
            result[i].meanings.append(definition)
          }
        }
      }
      if line.hasPrefix("# "), result[i].root.isEmpty,
        let m = line.groups(
          #"\{\{(infl of|inflection of|plural of|past participle of|present participle of|simple past of|comparative of|superlative of|en-ing form of)\|(?:en\|)?([A-Za-z-]+)(?:#[^|}]*)?([^}]*)"#
        ).first
      {
        let t = m[1] + m[3]
        result[i].root = m[2]
        let forms = [
          ("plural", "复数"), ("spast", "过去式"), ("simple past", "过去式"), ("ed-form", "过去式或过去分词"),
          ("s-verb", "第三人称单数"), ("ing", "现在分词"), ("present participle", "现在分词"),
          ("past participle", "过去分词"), ("comparative", "比较级"), ("superlative", "最高级"),
        ]
        result[i].form = forms.first { t.contains($0.0) }?.1 ?? "变形"
      }
    }
    return Array(result.prefix(10))
  }
  static func page(_ word: String) -> URL {
    URL(string: "https://en.wiktionary.org/wiki/")!.appendingPathComponent(
      word.replacingOccurrences(of: " ", with: "_"))
  }
  static func lookup(_ word: String, roots: Bool = true) async -> [Sense] {
    let key = "v3:" + word
    let cache = !word.contains(" ")
    if cache, let data = await WordCache.shared.get(key),
      let rows = try? JSONDecoder().decode([Sense].self, from: data)
    {
      return rows
    }
    let url = page(word).appending(queryItems: [URLQueryItem(name: "action", value: "raw")])
    guard !Task.isCancelled, let (data, res) = try? await Network.session.data(from: url),
      (res as? HTTPURLResponse)?.statusCode == 200
    else { return [] }
    var rows = parse(String(decoding: data, as: UTF8.self))
    if roots {
      for root in Set(rows.map(\.root).filter { !$0.isEmpty && $0 != word }).prefix(2) {
        let base = await lookup(root, roots: false)
        for i in rows.indices where rows[i].root == root {
          let meanings = base.filter { $0.pos == rows[i].pos }.flatMap(\.meanings)
          var seen = Set<String>()
          if !meanings.isEmpty {
            rows[i].meanings = Array(meanings.filter { seen.insert($0).inserted }.prefix(5))
          }
        }
      }
    }
    // Common glosses absent from the Mandarin translation tables.
    let supplements = [
      "go": ["v.": ["去", "走", "前往"]], "run": ["v.": ["跑", "运行", "经营"]],
      "record": ["v.": ["记录", "录制"], "adj.": ["创纪录的"]], "take advantage of": ["v.": ["利用", "占便宜"]],
    ]
    for i in rows.indices {
      if let extra = supplements[word]?[rows[i].pos] {
        rows[i].meanings = extra + rows[i].meanings.filter { !extra.contains($0) }
      }
    }
    if cache, roots, !rows.isEmpty, let encoded = try? JSONEncoder().encode(rows) {
      try? await WordCache.shared.put(key, encoded)
    }
    return rows
  }
  static func recording(_ file: String, cache: Bool) async throws -> Data {
    if cache, let data = await WordCache.shared.get(file) { return data }
    let name =
      file.prefix(1).uppercased() + file.dropFirst().replacingOccurrences(of: " ", with: "_")
    let hash = Insecure.MD5.hash(data: Data(name.utf8)).map { String(format: "%02x", $0) }.joined()
    let url = URL(string: "https://upload.wikimedia.org/wikipedia/commons/transcoded/")!
      .appendingPathComponent(String(hash.prefix(1))).appendingPathComponent(String(hash.prefix(2)))
      .appendingPathComponent(name).appendingPathComponent(name + ".mp3")
    let (data, res) = try await Network.session.data(from: url)
    guard res.mimeType == "audio/mpeg" else { throw Failure("录音不可用") }
    if cache { try? await WordCache.shared.put(file, data) }
    return data
  }
}
