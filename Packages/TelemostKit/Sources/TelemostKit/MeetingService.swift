import Foundation

/// Creates a Telemost meeting for the signed-in user: token, settings, API, one retry after a 401.
/// The Calendar extension and the app's "Create test meeting" button both go through here.
public struct MeetingService: Sendable {
    public let configuration: TelemostConfiguration
    public let tokens: TokenProvider
    public let settings: SharedSettings
    private let api: TelemostClient

    public init(
        configuration: TelemostConfiguration,
        store: any TokenStore,
        settings: SharedSettings,
        transport: any HTTPTransport = URLSessionTransport(),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.configuration = configuration
        self.settings = settings
        let oauth = OAuthClient(configuration: configuration, transport: transport, now: now)
        self.tokens = TokenProvider(store: store, oauth: oauth, now: now)
        self.api = TelemostClient(baseURL: configuration.apiBaseURL, transport: transport)
    }

    /// The production wiring: tokens and settings shared through the app group.
    public static func live(
        configuration: TelemostConfiguration = .fromBundle(),
        requestTimeout: TimeInterval = 10
    ) -> MeetingService {
        MeetingService(
            configuration: configuration,
            store: configuration.makeTokenStore(),
            settings: SharedSettings(appGroupIdentifier: configuration.appGroupIdentifier),
            transport: URLSessionTransport(timeout: requestTimeout)
        )
    }

    public func createMeeting() async throws -> Conference {
        guard configuration.hasClientID else { throw TelemostError.notConfigured }
        let request = ConferenceRequest(waitingRoomLevel: settings.waitingRoomLevel)
        do {
            let token = try await tokens.validAccessToken()
            do {
                return try await api.createConference(request, accessToken: token)
            } catch TelemostError.reauthenticationRequired {
                let fresh = try await tokens.refreshAfterRejection(of: token)
                return try await api.createConference(request, accessToken: fresh)
            }
        } catch TelemostError.reauthenticationRequired {
            settings.authFailureAt = Date()
            throw TelemostError.reauthenticationRequired
        }
    }
}

/// Runs `operation` and gives up with `TelemostError.timeout` after `seconds`.
public func withTimeout<T: Sendable>(
    seconds: TimeInterval,
    operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw TelemostError.timeout
        }
        defer { group.cancelAll() }
        guard let result = try await group.next() else { throw TelemostError.timeout }
        return result
    }
}
