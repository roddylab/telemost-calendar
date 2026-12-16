import AppKit
import SystemConfiguration
import TelemostKit

/// The app's state: sign-in, settings and the test meeting.
@MainActor
final class AppModel: ObservableObject {
    enum Phase: Equatable {
        case signedOut
        case signingIn
        /// The redirect goes to Yandex's code page: the user pastes the code here.
        case awaitingCode
        case signedIn
    }

    /// Picker value: the organization's default or one waiting room level.
    enum WaitingRoomChoice: Hashable, CaseIterable, Identifiable {
        case organizationDefault
        case level(WaitingRoomLevel)

        static var allCases: [WaitingRoomChoice] {
            [.organizationDefault] + WaitingRoomLevel.allCases.map { .level($0) }
        }

        var id: String {
            switch self {
            case .organizationDefault: return "default"
            case .level(let level): return level.rawValue
            }
        }
    }

    @Published private(set) var phase: Phase = .signedOut
    @Published private(set) var accountName: String?
    @Published private(set) var signInExpired = false
    @Published private(set) var errorMessage: String?
    /// Why Calendar could not get a meeting, reported by the extension.
    @Published private(set) var calendarError: String?
    @Published private(set) var lastMeeting: Conference?
    @Published private(set) var isCreatingMeeting = false
    @Published var code = ""
    @Published var waitingRoom: WaitingRoomChoice {
        didSet { service.settings.waitingRoomLevel = waitingRoom.level }
    }
    @Published var debugFakeConference: Bool {
        didSet { service.settings.debugFakeConference = debugFakeConference }
    }

    let configuration: TelemostConfiguration
    private let service: MeetingService
    private let authenticator = WebAuthenticator()
    private var pendingRequest: AuthorizationRequest?
    private var activationObserver: NSObjectProtocol?

    init(configuration: TelemostConfiguration = .fromBundle()) {
        self.configuration = configuration
        service = .live(configuration: configuration, requestTimeout: 15)
        waitingRoom = service.settings.waitingRoomLevel.map(WaitingRoomChoice.level) ?? .organizationDefault
        debugFakeConference = service.settings.debugFakeConference
        accountName = service.settings.accountName

        Task { await reloadState() }
        // The extension may have found the sign-in expired while the app was in the background.
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.reloadState() }
        }
    }

    var isConfigured: Bool { configuration.hasClientID }

    func reloadState() async {
        guard phase != .signingIn, phase != .awaitingCode else { return }
        do {
            let tokens = try await service.tokens.currentTokens()
            let expired = tokens?.isExpired(at: Date()) ?? false
            // Set by the extension or the test meeting when Yandex stopped accepting the token.
            let rejected = service.settings.authFailureAt != nil
            if tokens != nil, !expired, !rejected {
                phase = .signedIn
                signInExpired = false
            } else {
                phase = .signedOut
                signInExpired = tokens != nil || rejected
            }
        } catch {
            phase = .signedOut
            errorMessage = error.localizedDescription
        }
        accountName = service.settings.accountName
        if let report = service.settings.calendarError, Date().timeIntervalSince(report.date) < 3600 {
            calendarError = report.message
        } else {
            calendarError = nil
        }
    }

    /// The extension opened `telemostcalendar://calendar-error`.
    func handleOpenURL(_ url: URL) {
        guard url.scheme == SharedSettings.attentionURL.scheme else { return }
        NSApp.activate(ignoringOtherApps: true)
        Task { await reloadState() }
    }

    func dismissCalendarError() {
        service.settings.calendarError = nil
        calendarError = nil
    }

    // MARK: Sign-in

    func signIn() async {
        errorMessage = nil
        let oauth = OAuthClient(configuration: configuration)
        let request: AuthorizationRequest
        do {
            request = try oauth.makeAuthorizationRequest(
                deviceID: service.settings.deviceID,
                deviceName: Self.deviceName,
                forceConfirm: signInExpired
            )
        } catch {
            errorMessage = (error as? TelemostError)?.fullMessage ?? error.localizedDescription
            return
        }
        pendingRequest = request

        switch configuration.redirectKind {
        case .customScheme(let scheme):
            phase = .signingIn
            do {
                let callback = try await authenticator.authenticate(url: request.url, callbackScheme: scheme)
                let code = try OAuthClient.code(fromCallback: callback, expectedState: request.state)
                try await finishSignIn(code: code, request: request, oauth: oauth)
            } catch {
                phase = .signedOut
                show(error)
            }
        case .verificationCodePage:
            code = ""
            phase = .awaitingCode
            NSWorkspace.shared.open(request.url)
        }
    }

    func submitCode() async {
        guard let request = pendingRequest else { return }
        let entered = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entered.isEmpty else { return }
        errorMessage = nil
        phase = .signingIn
        do {
            try await finishSignIn(code: entered, request: request, oauth: OAuthClient(configuration: configuration))
        } catch {
            phase = .awaitingCode
            show(error)
        }
    }

    func reopenSignInPage() {
        if let url = pendingRequest?.url { NSWorkspace.shared.open(url) }
    }

    func cancelSignIn() {
        authenticator.cancel()
        pendingRequest = nil
        code = ""
        phase = .signedOut
    }

    private func finishSignIn(code: String, request: AuthorizationRequest, oauth: OAuthClient) async throws {
        let tokens = try await oauth.exchange(code: code, for: request)
        try await service.tokens.save(tokens)
        pendingRequest = nil
        self.code = ""
        service.settings.authFailureAt = nil
        dismissCalendarError()
        signInExpired = false
        phase = .signedIn

        let account = await YandexAccount.fetch(accessToken: tokens.accessToken, configuration: configuration)
        service.settings.accountName = account?.label
        accountName = account?.label
    }

    func signOut() async {
        do {
            try await service.tokens.signOut()
        } catch {
            show(error)
        }
        service.settings.accountName = nil
        service.settings.authFailureAt = nil
        accountName = nil
        lastMeeting = nil
        signInExpired = false
        phase = .signedOut
    }

    // MARK: Test meeting

    func createTestMeeting() async {
        errorMessage = nil
        isCreatingMeeting = true
        defer { isCreatingMeeting = false }
        do {
            #if DEBUG
            if debugFakeConference {
                lastMeeting = Conference(id: "00000000000000", joinURL: URL(string: "https://telemost.yandex.ru/j/00000000000000")!)
                return
            }
            #endif
            lastMeeting = try await service.createMeeting()
        } catch {
            show(error)
            if (error as? TelemostError)?.requiresSignIn == true {
                await reloadState()
            }
        }
    }

    func copyLastMeetingLink() {
        guard let url = lastMeeting?.joinURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    func openCalendar() {
        let calendar = URL(fileURLWithPath: "/System/Applications/Calendar.app")
        NSWorkspace.shared.openApplication(at: calendar, configuration: NSWorkspace.OpenConfiguration())
    }

    private func show(_ error: Error) {
        if (error as? TelemostError) == .authorizationCancelled { return }
        errorMessage = (error as? TelemostError)?.fullMessage ?? error.localizedDescription
    }

    /// The Mac's name from Sharing settings, shown in the Yandex account's list of devices.
    static var deviceName: String {
        (SCDynamicStoreCopyComputerName(nil, nil) as String?) ?? Host.current().localizedName ?? "Mac"
    }
}

extension AppModel.WaitingRoomChoice {
    var level: WaitingRoomLevel? {
        if case .level(let level) = self { return level }
        return nil
    }
}
