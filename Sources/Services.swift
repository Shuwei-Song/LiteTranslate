import CryptoKit
import Foundation
import Security
import Translation

enum Vault {
  static let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "io.github.shuwei-song.LiteTranslate",
    kSecAttrAccount as String: "Azure",
  ]
  static func read() -> String {
    var q = query
    var item: CFTypeRef?
    q[kSecReturnData as String] = true
    guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
      let data = item as? Data
    else { return "" }
    return String(decoding: data, as: UTF8.self)
  }
  static func save(_ key: String) throws {
    let values = [kSecValueData as String: Data(key.utf8)]
    var code = SecItemUpdate(query as CFDictionary, values as CFDictionary)
    if code == errSecItemNotFound {
      code = SecItemAdd(query.merging(values) { $1 } as CFDictionary, nil)
    }
    if code != errSecSuccess { throw Failure("写入钥匙串失败（\(code)）") }
  }
}

final class Network: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  static let session: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.urlCache = nil
    c.httpCookieStorage = nil
    c.timeoutIntervalForRequest = 7
    c.timeoutIntervalForResource = 12
    c.httpAdditionalHeaders = [
      "User-Agent": "LiteTranslate/0.1 (https://github.com/Shuwei-Song/LiteTranslate)"
    ]
    return URLSession(configuration: c, delegate: Network(), delegateQueue: nil)
  }()
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}
enum Translate {
  static func azure(_ text: String, key: String, region: String) async throws -> String {
    guard !key.isEmpty else { throw Failure("请在设置中配置 Azure 或启用离线翻译") }
    var request = URLRequest(
      url: URL(
        string:
          "https://api.cognitive.microsofttranslator.com/translate?api-version=3.0&from=en&to=zh-Hans"
      )!)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(key, forHTTPHeaderField: "Ocp-Apim-Subscription-Key")
    if !region.isEmpty && region != "global" {
      request.setValue(region, forHTTPHeaderField: "Ocp-Apim-Subscription-Region")
    }
    request.httpBody = try JSONEncoder().encode([["Text": text]])
    let (data, response) = try await Network.session.data(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    struct Reply: Decodable {
      struct Line: Decodable { let text: String }
      let translations: [Line]
    }
    guard status == 200,
      let value = try? JSONDecoder().decode([Reply].self, from: data).first?.translations.first?
        .text
    else {
      throw Failure("Azure 请求失败（\(status)），请检查密钥、区域或额度")
    }
    return value
  }

  @available(macOS 26, *)
  static func offline(_ text: String) async throws -> String {
    let en = Locale.Language(identifier: "en-US")
    let zh = Locale.Language(identifier: "zh-Hans")
    guard await LanguageAvailability().status(from: en, to: zh) == .installed else {
      throw Failure("请在系统设置的语言与地区中下载中英文翻译语言包")
    }
    let session = TranslationSession(installedSource: en, target: zh)
    return try await session.translate(text).targetText
  }
  static func run(_ text: String) async throws -> (String, String) {
    let prefs = UserDefaults.standard
    let key = Vault.read()
    var provider = "Azure"
    var output = [String]()
    for paragraph in text.components(separatedBy: "\n\n") {
      try Task.checkCancellation()
      do {
        if provider != "Azure" { throw Failure("已切换离线翻译") }
        output.append(
          try await azure(paragraph, key: key, region: prefs.string(forKey: "region") ?? ""))
      } catch {
        try Task.checkCancellation()
        guard prefs.bool(forKey: "offline"), #available(macOS 26, *) else { throw error }
        provider = "macOS 离线"
        output.append(try await offline(paragraph))
      }
    }
    return (output.joined(separator: "\n\n"), provider)
  }
}

actor WordCache {
  static let shared = WordCache()
  let folder = URL.cachesDirectory.appending(path: "io.github.shuwei-song.LiteTranslate/Words")
  let fm = FileManager.default
  let limit = 20_000_000
  func url(_ key: String) -> URL {
    folder.appending(
      path: SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined())
  }
  func get(_ key: String) -> Data? {
    let file = url(key)
    guard let data = try? Data(contentsOf: file) else { return nil }
    try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
    return data
  }
  func put(_ key: String, _ data: Data) throws {
    guard data.count < limit else { return }
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    try data.write(to: url(key), options: .atomic)
    let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
    let files = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys)).map
    {
      ($0, try $0.resourceValues(forKeys: keys))
    }.sorted {
      ($0.1.contentModificationDate ?? .distantPast)
        < ($1.1.contentModificationDate ?? .distantPast)
    }
    var size = files.reduce(0) { $0 + ($1.1.fileSize ?? 0) }
    for (file, info) in files where size > limit {
      try fm.removeItem(at: file)
      size -= info.fileSize ?? 0
    }
  }
}
