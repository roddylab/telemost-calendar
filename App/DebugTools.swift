#if DEBUG
import Foundation
import TelemostKit

/// Checks for development builds, started from Terminal:
///
///     "Интеграция Яндекс Телемост в календарь MacOS.app/Contents/MacOS/TelemostCalendar" -TMKeychainSelfTest
///     "Интеграция Яндекс Телемост в календарь MacOS.app/Contents/MacOS/TelemostCalendar" -TMSeedFakeToken
///     "Интеграция Яндекс Телемост в календарь MacOS.app/Contents/MacOS/TelemostCalendar" -TMFakeConference on|off
///
/// The first writes, reads and deletes a keychain item in the shared access group.
/// The second stores a token Yandex will reject, to walk the extension's sign-in-again path.
enum DebugTools {
    static func runIfRequested() {
        let arguments = ProcessInfo.processInfo.arguments
        let configuration = TelemostConfiguration.fromBundle()
        let store = configuration.makeTokenStore()

        if arguments.contains("-TMKeychainSelfTest") {
            let probe = KeychainTokenStore(
                accessGroup: configuration.appGroupIdentifier,
                service: KeychainTokenStore.defaultService + ".selftest"
            )
            let tokens = TokenSet(accessToken: "probe", refreshToken: nil, expiresAt: nil, issuedAt: Date(), scope: nil)
            do {
                try probe.save(tokens)
                let loaded = try probe.load()
                try probe.delete()
                print("keychain self-test: group=\(configuration.appGroupIdentifier) roundtrip=\(loaded?.accessToken == "probe")")
                exit(loaded?.accessToken == "probe" ? 0 : 1)
            } catch {
                print("keychain self-test failed: \(error)")
                exit(2)
            }
        }

        if let index = arguments.firstIndex(of: "-TMFakeConference"), index + 1 < arguments.count {
            let enabled = ["on", "yes", "1", "true"].contains(arguments[index + 1].lowercased())
            SharedSettings(appGroupIdentifier: configuration.appGroupIdentifier).debugFakeConference = enabled
            print("fake conference \(enabled ? "on" : "off")")
            exit(0)
        }

        if arguments.contains("-TMSeedFakeToken") {
            let now = Date()
            let tokens = TokenSet(
                accessToken: "fake-token-for-testing",
                refreshToken: "1:fake-refresh-token",
                expiresAt: now.addingTimeInterval(365 * 24 * 3600),
                issuedAt: now,
                scope: nil
            )
            do {
                try store.save(tokens)
                SharedSettings(appGroupIdentifier: configuration.appGroupIdentifier).authFailureAt = nil
                print("seeded a fake token in group \(configuration.appGroupIdentifier)")
                exit(0)
            } catch {
                print("seeding failed: \(error)")
                exit(2)
            }
        }
    }
}
#endif
