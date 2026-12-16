import Foundation

/// Hands out a working OAuth token and refreshes it in advance.
///
/// Yandex recommends refreshing long-lived tokens every three months; the refresh token
/// lives as long as the token itself, so a refresh that never happens ends in a new sign-in.
public actor TokenProvider {
    /// Refresh once the token is this old.
    public static let refreshAge: TimeInterval = 90 * 24 * 3600
    /// Refresh at the latest this long before the token ends.
    public static let refreshMargin: TimeInterval = 7 * 24 * 3600

    private let store: any TokenStore
    private let oauth: OAuthClient
    private let now: @Sendable () -> Date

    public init(store: any TokenStore, oauth: OAuthClient, now: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.oauth = oauth
        self.now = now
    }

    public func currentTokens() throws -> TokenSet? {
        try store.load()
    }

    public func save(_ tokens: TokenSet) throws {
        try store.save(tokens)
    }

    public func signOut() throws {
        try store.delete()
    }

    /// `true` when the token is old enough, or close enough to its end, to refresh it now.
    nonisolated public static func needsRefresh(_ tokens: TokenSet, at date: Date) -> Bool {
        if date.timeIntervalSince(tokens.issuedAt) >= refreshAge { return true }
        guard let expiresAt = tokens.expiresAt else { return false }
        let lifetime = expiresAt.timeIntervalSince(tokens.issuedAt)
        let margin = min(refreshMargin, max(lifetime / 2, 0))
        return tokens.expiresSoon(at: date, margin: margin)
    }

    /// A token for an API call. A failed refresh does not matter while the old token still works.
    public func validAccessToken() async throws -> String {
        guard let tokens = try store.load() else { throw TelemostError.notSignedIn }
        let date = now()
        guard Self.needsRefresh(tokens, at: date) else { return tokens.accessToken }
        do {
            return try await refresh(tokens).accessToken
        } catch {
            if !tokens.isExpired(at: date) { return tokens.accessToken }
            throw Self.mapRefreshFailure(error)
        }
    }

    /// The API answered 401 to `rejectedToken`: try one refresh, otherwise a new sign-in is needed.
    public func refreshAfterRejection(of rejectedToken: String) async throws -> String {
        guard let tokens = try store.load() else { throw TelemostError.notSignedIn }
        if tokens.accessToken != rejectedToken {
            // Another process already refreshed the token.
            return tokens.accessToken
        }
        do {
            let fresh = try await refresh(tokens)
            guard fresh.accessToken != rejectedToken else { throw TelemostError.reauthenticationRequired }
            return fresh.accessToken
        } catch {
            throw Self.mapRefreshFailure(error)
        }
    }

    private func refresh(_ tokens: TokenSet) async throws -> TokenSet {
        guard let refreshToken = tokens.refreshToken else { throw TelemostError.reauthenticationRequired }
        var fresh = try await oauth.refresh(refreshToken)
        if fresh.refreshToken == nil { fresh.refreshToken = refreshToken }
        try store.save(fresh)
        return fresh
    }

    private static func mapRefreshFailure(_ error: Error) -> Error {
        switch error as? TelemostError {
        case .oauth?, .reauthenticationRequired?:
            return TelemostError.reauthenticationRequired
        default:
            return error
        }
    }
}
