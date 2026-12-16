import Foundation

/// Build-time settings shared by the app and the Calendar extension.
///
/// Values come from `Config/Shared.xcconfig` (and an optional `Config/Local.xcconfig`)
/// through the `TM*` keys of each target's Info.plist.
public struct TelemostConfiguration: Sendable, Equatable {
    /// Public identifier of the Yandex OAuth application. Empty in builds without one.
    public var clientID: String
    /// Redirect URI registered for the OAuth application.
    public var redirectURI: String
    /// App group shared by the app and the extension: settings live there,
    /// and it doubles as the keychain access group for the tokens.
    public var appGroupIdentifier: String
    /// `true`: tokens live in the keychain access group named like the app group (needs a provisioning profile).
    /// `false`: development builds without a profile keep them in a file in the app group container.
    public var keychainSharing: Bool

    public var oauthBaseURL: URL
    public var apiBaseURL: URL
    public var loginInfoURL: URL

    public static let defaultOAuthBaseURL = URL(string: "https://oauth.yandex.ru")!
    public static let defaultAPIBaseURL = URL(string: "https://cloud-api.yandex.net/v1/telemost-api")!
    public static let defaultLoginInfoURL = URL(string: "https://login.yandex.ru/info")!
    public static let verificationCodeRedirectURI = "https://oauth.yandex.ru/verification_code"

    public init(
        clientID: String,
        redirectURI: String,
        appGroupIdentifier: String,
        keychainSharing: Bool = true,
        oauthBaseURL: URL = TelemostConfiguration.defaultOAuthBaseURL,
        apiBaseURL: URL = TelemostConfiguration.defaultAPIBaseURL,
        loginInfoURL: URL = TelemostConfiguration.defaultLoginInfoURL
    ) {
        self.clientID = clientID
        self.redirectURI = redirectURI
        self.appGroupIdentifier = appGroupIdentifier
        self.keychainSharing = keychainSharing
        self.oauthBaseURL = oauthBaseURL
        self.apiBaseURL = apiBaseURL
        self.loginInfoURL = loginInfoURL
    }

    /// `true` when the build carries a Yandex OAuth `client_id`.
    public var hasClientID: Bool { !clientID.isEmpty }

    /// How the app receives the authorization code after the user signs in.
    public enum RedirectKind: Sendable, Equatable {
        /// A custom URL scheme that `ASWebAuthenticationSession` can intercept, e.g. `telemostcal://oauth`.
        case customScheme(String)
        /// Yandex's own page that shows the code; the user copies it into the app.
        case verificationCodePage
    }

    public var redirectKind: RedirectKind {
        if let scheme = URL(string: redirectURI)?.scheme?.lowercased(),
           scheme != "http", scheme != "https" {
            return .customScheme(scheme)
        }
        return .verificationCodePage
    }

    /// Where the tokens are kept for this build.
    public func makeTokenStore() -> any TokenStore {
        if keychainSharing || appGroupIdentifier.isEmpty {
            return KeychainTokenStore(accessGroup: appGroupIdentifier)
        }
        return AppGroupFileTokenStore(appGroupIdentifier: appGroupIdentifier)
    }

    /// Reads the configuration from the `TM*` keys of a bundle's Info.plist.
    public static func fromBundle(_ bundle: Bundle = .main) -> TelemostConfiguration {
        func value(_ key: String) -> String {
            let raw = (bundle.object(forInfoDictionaryKey: key) as? String) ?? ""
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            // An unexpanded build setting means the value was never configured.
            return trimmed.contains("$(") ? "" : trimmed
        }
        let redirect = value("TMYandexRedirectURI")
        return TelemostConfiguration(
            clientID: value("TMYandexClientID"),
            redirectURI: redirect.isEmpty ? verificationCodeRedirectURI : redirect,
            appGroupIdentifier: value("TMAppGroupIdentifier"),
            keychainSharing: value("TMKeychainSharing").uppercased() != "NO"
        )
    }
}
