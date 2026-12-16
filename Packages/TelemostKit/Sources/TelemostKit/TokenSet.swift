import Foundation

/// The OAuth token and refresh token Yandex issued, as kept in the keychain.
public struct TokenSet: Codable, Sendable, Equatable {
    public var accessToken: String
    public var refreshToken: String?
    /// `nil` when Yandex did not send `expires_in`.
    public var expiresAt: Date?
    public var issuedAt: Date
    public var scope: String?

    public init(accessToken: String, refreshToken: String?, expiresAt: Date?, issuedAt: Date, scope: String?) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.issuedAt = issuedAt
        self.scope = scope
    }

    public func isExpired(at now: Date) -> Bool {
        guard let expiresAt else { return false }
        return expiresAt <= now
    }

    /// `true` when the token ends within `margin` seconds: time to refresh it in advance.
    public func expiresSoon(at now: Date, margin: TimeInterval) -> Bool {
        guard let expiresAt else { return false }
        return expiresAt.timeIntervalSince(now) <= margin
    }
}

/// Body of a successful `POST https://oauth.yandex.ru/token`.
struct OAuthTokenResponse: Decodable {
    let tokenType: String?
    let accessToken: String
    let expiresIn: Double?
    let refreshToken: String?
    let scope: String?

    enum CodingKeys: String, CodingKey {
        case tokenType = "token_type"
        case accessToken = "access_token"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case scope
    }

    func tokenSet(issuedAt: Date) -> TokenSet {
        TokenSet(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: expiresIn.map { issuedAt.addingTimeInterval($0) },
            issuedAt: issuedAt,
            scope: scope
        )
    }
}

/// Body of an error from Yandex OAuth or the Telemost API.
struct ErrorBody: Decodable {
    let error: String?
    let errorDescription: String?
    let message: String?
    let description: String?

    enum CodingKeys: String, CodingKey {
        case error
        case errorDescription = "error_description"
        case message
        case description
    }

    static func parse(_ data: Data) -> ErrorBody? {
        try? JSONDecoder().decode(ErrorBody.self, from: data)
    }
}
