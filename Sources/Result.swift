import Foundation

struct ResultCard {
  var text: String
  var source: String
  var word = ""
  var senses: [Sense] = []
  static func resolve(_ input: Selection) async throws -> ResultCard {
    if input.local { return ResultCard(text: try input.restore(input.text), source: "繁 → 简") }
    if let query = input.query {
      let word = query == query.uppercased() ? query : query.lowercased()
      var rows = await Wiki.lookup(word)
      try Task.checkCancellation()
      let phrase = word.contains(" ")
      if !rows.isEmpty && (!phrase || rows.contains(where: { !$0.meanings.isEmpty })) {
        var provider = "Wiktionary"
        var supplement = ""
        if !rows.contains(where: { !$0.meanings.isEmpty })
          || rows.contains(where: { !$0.root.isEmpty && $0.meanings.isEmpty })
        {
          if let (extra, origin) = try? await Translate.run(word) {
            provider += " + " + origin
            supplement = extra
          }
        }
        let filtered = rows.filter { !$0.meanings.isEmpty || !$0.root.isEmpty }
        if !filtered.isEmpty { rows = filtered }
        var copy = rows.map(\.label).joined(separator: "\n")
        if !supplement.isEmpty { copy += "\n" + supplement }
        return ResultCard(text: copy, source: provider, word: word, senses: rows)
      }
      let (value, provider) = try await Translate.run(query)
      return ResultCard(text: value, source: provider)
    }
    let (value, provider) = try await Translate.run(input.text)
    return ResultCard(text: try input.restore(value), source: provider)
  }
}
