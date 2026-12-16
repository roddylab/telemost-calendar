import Foundation

/// One sign-in attempt: what the app must remember between opening the Yandex page
/// and receiving the code.
public struct AuthorizationRequest: Sendable, Equatable {
    public let url: URL
    public let pkce: PKCE
    public let state: String
    public let deviceID: String
    public let deviceName: String
}

/// Yandex OAuth 2.0 with PKCE and without `client_secret`.
///
/// Docs: https://yandex.ru/dev/id/doc/ru/codes/code-url and
/// https://yandex.ru/dev/id/doc/ru/tokens/refresh-client
public struct OAuthClient: Sendable {
    public let configuration: TelemostConfiguration
    private let transport: any HTTPTransport
    private let now: @Sendable () -> Date

    public init(
        configuration: TelemostConfiguration,
        transport: any HTTPTransport = URLSessionTransport(),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.configuration = configuration
        self.transport = transport
        self.now = now
    }

    private var tokenURL: URL { configuration.oauthBaseURL.appendingPathComponent("token") }

    /// Builds the `https://oauth.yandex.ru/authorize?...` address to open in the sign-in window.
    ///
    /// No `scope` is sent, so the token gets every right the OAuth application was registered with.
    public func makeAuthorizationRequest(
        deviceID: String,
        deviceName: String,
        forceConfirm: Bool = false,
        pkce: PKCE = .generate(),
        state: String = PKCE.randomURLSafeString(byteCount: 16)
    ) throws -> AuthorizationRequest {
        guard configuration.hasClientID else { throw TelemostError.notConfigured }
        var components = URLComponents(
            url: configuration.oauthBaseURL.appendingPathComponent("authorize"),
            resolvingAgainstBaseURL: false
        )!
        var items = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: configuration.clientID),
            URLQueryItem(name: "redirect_uri", value: configuration.redirectURI),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: PKCE.method),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "device_id", value: deviceID),
            URLQueryItem(name: "device_name", value: String(deviceName.prefix(100))),
        ]
        if forceConfirm {
            items.append(URLQueryItem(name: "force_confirm", value: "yes"))
        }
        components.queryItems = items
        // URLComponents leaves "+" alone in queries, and some servers read it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
        return AuthorizationRequest(
            url: components.url!,
            pkce: pkce,
            state: state,
            deviceID: deviceID,
            deviceName: deviceName
        )
    }

    /// Takes the code out of the redirect, e.g. `telemostcal://oauth?code=1234567&state=...`.
    public static func code(fromCallback url: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func item(_ name: String) -> String? { items.first { $0.name == name }?.value }

        if let error = item("error") {
            if error == "access_denied" { throw TelemostError.authorizationCancelled }
            throw TelemostError.oauth(code: error, description: item("error_description"))
        }
        guard item("state") == expectedState else { throw TelemostError.stateMismatch }
        guard let code = item("code"), !code.isEmpty else { throw TelemostError.invalidResponse }
        return code
    }

    /// Exchanges the confirmation code for tokens.
    public func exchange(code: String, for request: AuthorizationRequest) async throws -> TokenSet {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await requestTokens([
            ("grant_type", "authorization_code"),
            ("code", trimmed),
            ("client_id", configuration.clientID),
            ("code_verifier", request.pkce.verifier),
            ("device_id", request.deviceID),
            ("device_name", String(request.deviceName.prefix(100))),
        ])
    }

    /// Exchanges the refresh token for a new token pair.
    public func refresh(_ refreshToken: String) async throws -> TokenSet {
        try await requestTokens([
            ("grant_type", "refresh_token"),
            ("refresh_token", refreshToken),
            ("client_id", configuration.clientID),
        ])
    }

    private func requestTokens(_ fields: [(String, String)]) async throws -> TokenSet {
        guard configuration.hasClientID else { throw TelemostError.notConfigured }
        let (data, response) = try await transport.send(.form(url: tokenURL, fields: fields))
        switch response.statusCode {
        case 200:
            guard let body = try? JSONDecoder().decode(OAuthTokenResponse.self, from: data) else {
                throw TelemostError.invalidResponse
            }
            return body.tokenSet(issuedAt: now())
        case 429:
            throw TelemostError.rateLimited
        default:
            let body = ErrorBody.parse(data)
            if let code = body?.error {
                throw TelemostError.oauth(code: code, description: body?.errorDescription)
            }
            throw TelemostError.server(status: response.statusCode, code: nil, message: nil)
        }
    }
}
