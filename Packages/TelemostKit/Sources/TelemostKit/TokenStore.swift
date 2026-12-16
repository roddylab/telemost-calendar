import Foundation
import Security

/// Where the tokens live between launches.
public protocol TokenStore: Sendable {
    func load() throws -> TokenSet?
    func save(_ tokens: TokenSet) throws
    func delete() throws
}

/// Tokens in the data protection keychain, in an access group shared by the app and the extension.
///
/// On macOS an app group of the form `<TEAM ID>.<name>` also serves as a keychain access group,
/// so the app and the extension need only the `com.apple.security.application-groups` entitlement.
public struct KeychainTokenStore: TokenStore {
    public static let defaultService = "com.roddylab.telemost-calendar.oauth"
    public static let defaultAccount = "yandex"

    public let service: String
    public let account: String
    public let accessGroup: String?

    public init(
        accessGroup: String?,
        service: String = KeychainTokenStore.defaultService,
        account: String = KeychainTokenStore.defaultAccount
    ) {
        self.accessGroup = (accessGroup?.isEmpty ?? true) ? nil : accessGroup
        self.service = service
        self.account = account
    }

    private var baseQuery: [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true,
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    public func load() throws -> TokenSet? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else { throw TelemostError.invalidResponse }
            do {
                return try JSONDecoder.tokens.decode(TokenSet.self, from: data)
            } catch {
                // A record we cannot read is as good as none: the user signs in again.
                try? delete()
                return nil
            }
        case errSecItemNotFound:
            return nil
        default:
            throw TelemostError.keychain(status: status)
        }
    }

    public func save(_ tokens: TokenSet) throws {
        let data = try JSONEncoder.tokens.encode(tokens)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            kSecAttrLabel as String: "Telemost for Calendar",
        ]
        var status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = baseQuery
            item.merge(attributes) { _, new in new }
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw TelemostError.keychain(status: status) }
    }

    public func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw TelemostError.keychain(status: status)
        }
    }
}

/// Tokens in memory, for tests and previews.
public final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var tokens: TokenSet?

    public init(_ tokens: TokenSet? = nil) {
        self.tokens = tokens
    }

    public func load() throws -> TokenSet? {
        lock.withLock { tokens }
    }

    public func save(_ tokens: TokenSet) throws {
        lock.withLock { self.tokens = tokens }
    }

    public func delete() throws {
        lock.withLock { tokens = nil }
    }
}

extension JSONEncoder {
    static var tokens: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    static var tokens: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// Tokens in a file inside the app group container, readable only by apps of the same team
/// with that app group. Only for development builds without a provisioning profile
/// (`TM_KEYCHAIN_SHARING = NO`), where the shared keychain group is not available.
public struct AppGroupFileTokenStore: TokenStore {
    public let fileURL: URL?

    public init(appGroupIdentifier: String) {
        fileURL = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)?
            .appendingPathComponent("Library/Application Support/oauth-tokens.json")
    }

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func load() throws -> TokenSet? {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder.tokens.decode(TokenSet.self, from: data)
    }

    public func save(_ tokens: TokenSet) throws {
        guard let fileURL else { throw TelemostError.keychain(status: errSecNotAvailable) }
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder.tokens.encode(tokens).write(to: fileURL, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    public func delete() throws {
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }
}
