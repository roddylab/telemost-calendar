import AppKit
import AuthenticationServices
import TelemostKit

/// Opens the Yandex sign-in page and waits for the redirect to the app's own URL scheme.
@MainActor
final class WebAuthenticator: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        defer { session = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let resume = ResumeOnce(continuation)
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: callbackScheme,
                completionHandler: Self.completionHandler(resuming: resume)
            )
            session.presentationContextProvider = self
            // Reuse the browser's Yandex sign-in when there is one.
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                resume.resume(throwing: TelemostError.authorizationCancelled)
            }
        }
    }

    func cancel() {
        session?.cancel()
    }

    /// The session calls this from its own XPC queue, not the main thread. Made outside the main actor,
    /// so Swift does not insert a main-thread check that stops the app when the redirect arrives.
    private nonisolated static func completionHandler(
        resuming resume: ResumeOnce
    ) -> @Sendable (URL?, (any Error)?) -> Void {
        { callbackURL, error in
            if let callbackURL {
                resume.resume(returning: callbackURL)
            } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                resume.resume(throwing: TelemostError.authorizationCancelled)
            } else {
                resume.resume(throwing: error ?? TelemostError.invalidResponse)
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let anchor: @MainActor () -> ASPresentationAnchor = {
            NSApp.keyWindow ?? NSApp.windows.first { $0.isVisible } ?? ASPresentationAnchor()
        }
        if Thread.isMainThread {
            return MainActor.assumeIsolated(anchor)
        }
        return DispatchQueue.main.sync { MainActor.assumeIsolated(anchor) }
    }
}

/// A continuation that ignores a second resume, since the session may report twice.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?

    init(_ continuation: CheckedContinuation<URL, Error>) {
        self.continuation = continuation
    }

    func resume(returning url: URL) {
        take()?.resume(returning: url)
    }

    func resume(throwing error: Error) {
        take()?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<URL, Error>? {
        lock.withLock {
            defer { continuation = nil }
            return continuation
        }
    }
}
