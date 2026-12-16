import Foundation

/// Everything that can go wrong between Calendar, Yandex OAuth and the Telemost API,
/// with texts the user can act on.
public enum TelemostError: Error, Sendable, Equatable {
    /// The build has no Yandex OAuth `client_id`.
    case notConfigured
    /// No tokens in the keychain: the user never signed in or signed out.
    case notSignedIn
    /// The token expired or was revoked and could not be refreshed.
    case reauthenticationRequired
    /// 403 `ApiRestrictedToOrganizations`: a personal Yandex account.
    case restrictedToOrganizations
    /// Another 403 from the API.
    case accessDenied(message: String?)
    /// 429 from the API or OAuth.
    case rateLimited
    /// No connection, DNS failure, TLS failure and the like.
    case offline
    /// No answer in time.
    case timeout
    /// An unexpected HTTP status from the API.
    case server(status: Int, code: String?, message: String?)
    /// A response that does not match the API specification.
    case invalidResponse
    /// An error answer from Yandex OAuth, e.g. `bad_verification_code`.
    case oauth(code: String, description: String?)
    /// The returned `state` differs from the one sent: the response is not ours.
    case stateMismatch
    /// The user closed the sign-in window.
    case authorizationCancelled
    /// A keychain call failed with this `OSStatus`.
    case keychain(status: Int32)

    init(urlError: URLError) {
        switch urlError.code {
        case .timedOut:
            self = .timeout
        default:
            self = .offline
        }
    }

    /// Errors the user has to fix in the app. Calendar shows its own generic text for any
    /// extension error, so for these the extension opens the app with an explanation.
    public var needsUserAttention: Bool {
        switch self {
        case .notConfigured, .notSignedIn, .reauthenticationRequired, .restrictedToOrganizations, .accessDenied, .keychain:
            return true
        default:
            return false
        }
    }

    /// Errors after which only a new sign-in helps.
    public var requiresSignIn: Bool {
        switch self {
        case .notSignedIn, .reauthenticationRequired:
            return true
        default:
            return false
        }
    }
}

extension TelemostError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .notConfigured:
            return L10n.string("error.notConfigured", "This build has no Yandex application ID.")
        case .notSignedIn:
            return L10n.string("error.notSignedIn", "You are not signed in with Yandex.")
        case .reauthenticationRequired:
            return L10n.string("error.reauthenticationRequired", "Your Yandex sign-in has expired or access was revoked.")
        case .restrictedToOrganizations:
            return L10n.string("error.restrictedToOrganizations", "Telemost meetings can only be created by Yandex 360 for Business accounts.")
        case .accessDenied(let message):
            let base = L10n.string("error.accessDenied", "Yandex denied access to Telemost.")
            return message.map { "\(base) \($0)" } ?? base
        case .rateLimited:
            return L10n.string("error.rateLimited", "Too many requests to Telemost. Try again in a minute.")
        case .offline:
            return L10n.string("error.offline", "No connection to Yandex. Check the internet connection.")
        case .timeout:
            return L10n.string("error.timeout", "Yandex did not answer in time. Try again.")
        case .server(let status, let code, let message):
            let base = L10n.string("error.server", "Telemost could not create the meeting.")
            let detail = [code, message].compactMap { $0 }.joined(separator: ": ")
            return detail.isEmpty ? "\(base) (HTTP \(status))" : "\(base) (HTTP \(status), \(detail))"
        case .invalidResponse:
            return L10n.string("error.invalidResponse", "Unexpected answer from Yandex.")
        case .oauth(let code, let description):
            if code == "bad_verification_code" || code == "invalid_grant" {
                return L10n.string("error.badCode", "The confirmation code is wrong or expired. Sign in again.")
            }
            let base = L10n.string("error.oauth", "Yandex sign-in failed.")
            return "\(base) (\([code, description].compactMap { $0 }.joined(separator: ": ")))"
        case .stateMismatch:
            return L10n.string("error.stateMismatch", "The sign-in response does not belong to this request. Sign in again.")
        case .authorizationCancelled:
            return L10n.string("error.cancelled", "Sign-in was cancelled.")
        case .keychain(let status):
            let base = L10n.string("error.keychain", "Could not access the keychain.")
            return "\(base) (OSStatus \(status))"
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .notConfigured:
            return L10n.string("recovery.notConfigured", "Set YANDEX_CLIENT_ID in Config/Local.xcconfig and rebuild.")
        case .notSignedIn, .reauthenticationRequired:
            return L10n.string("recovery.signIn", "Open the Yandex Telemost integration for macOS Calendar app and sign in with Yandex.")
        case .restrictedToOrganizations:
            return L10n.string("recovery.business", "Sign in with your work account of Yandex 360 for Business.")
        default:
            return nil
        }
    }

    /// One line for places that show only a single string, such as Calendar's error alert.
    public var fullMessage: String {
        [errorDescription, recoverySuggestion].compactMap { $0 }.joined(separator: " ")
    }
}

enum L10n {
    static func string(_ key: StaticString, _ english: String.LocalizationValue) -> String {
        String(localized: key, defaultValue: english, bundle: .module)
    }
}
