import Foundation

/// The signed-in account, read from `login.yandex.ru/info`.
///
/// It works only when the OAuth application also has the "login:info" right;
/// without it the app simply shows "Signed in" with no name.
public struct YandexAccount: Decodable, Sendable, Equatable {
    public let login: String?
    public let displayName: String?
    public let realName: String?
    public let defaultEmail: String?

    enum CodingKeys: String, CodingKey {
        case login
        case displayName = "display_name"
        case realName = "real_name"
        case defaultEmail = "default_email"
    }

    /// The best name to show: real name, then email, then display name, then login.
    public var label: String? {
        [realName, defaultEmail, displayName, login]
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
    }

    public static func fetch(
        accessToken: String,
        configuration: TelemostConfiguration,
        transport: any HTTPTransport = URLSessionTransport()
    ) async -> YandexAccount? {
        var components = URLComponents(url: configuration.loginInfoURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "format", value: "json")]
        var request = URLRequest(url: components.url!)
        request.setValue("OAuth \(accessToken)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await transport.send(request), response.statusCode == 200 else {
            return nil
        }
        return try? JSONDecoder().decode(YandexAccount.self, from: data)
    }
}
