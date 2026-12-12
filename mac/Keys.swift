import Foundation
import Security

enum Keys {
  static let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: Bundle.main.bundleIdentifier ?? "dev.resumegrader.desktop",
    kSecAttrAccount as String: "OpenRouter",
  ]
  static func read() throws -> String? {
    var attributes = query
    attributes[kSecReturnData as String] = true
    var item: CFTypeRef?
    let status = SecItemCopyMatching(attributes as CFDictionary, &item)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = item as? Data,
      let key = String(data: data, encoding: .utf8), !key.isEmpty
    else {
      throw Problem(error: "Unlock your login keychain and allow Resume Grader to read its key.")
    }
    return key
  }
  static func save(_ value: String) throws {
    let key = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard key.hasPrefix("sk-or-"), key.count > 15, !key.contains(where: { $0.isWhitespace }) else {
      throw Problem(error: "Enter an OpenRouter key starting with sk-or- and no spaces.")
    }
    let fields = [kSecValueData as String: Data(key.utf8)]
    var status = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
    if status == errSecItemNotFound {
      var item = query
      item[kSecAttrLabel as String] = "Resume Grader • OpenRouter"
      item[kSecValueData as String] = Data(key.utf8)
      status = SecItemAdd(item as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw Problem(error: "Keychain could not save this key.") }
  }
  static func remove() throws {
    let status = SecItemDelete(query as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw Problem(error: "Could not remove the saved key.")
    }
  }
}
