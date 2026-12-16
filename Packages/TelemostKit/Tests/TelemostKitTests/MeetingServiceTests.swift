import Foundation
import XCTest
@testable import TelemostKit

final class MeetingServiceTests: XCTestCase {
    private let day: TimeInterval = 24 * 3600
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "TelemostKitTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func tokens(issued: Date, lifetime: TimeInterval = 365 * 24 * 3600, access: String = "old-token") -> TokenSet {
        TokenSet(accessToken: access, refreshToken: "1:refresh", expiresAt: issued.addingTimeInterval(lifetime), issuedAt: issued, scope: nil)
    }

    private func service(store: TokenStore, transport: MockTransport, clock: TestClock) -> MeetingService {
        MeetingService(
            configuration: .test,
            store: store,
            settings: SharedSettings(defaults: defaults),
            transport: transport,
            now: { clock.now }
        )
    }

    func testFreshTokenGoesStraightToAPI() async throws {
        let clock = TestClock()
        let store = InMemoryTokenStore(tokens(issued: clock.now))
        let transport = MockTransport([.json(201, try Fixture.data("conference-short"))])
        let settings = SharedSettings(defaults: defaults)
        settings.waitingRoomLevel = .everyoneExceptHosts

        let conference = try await service(store: store, transport: transport, clock: clock).createMeeting()

        XCTAssertEqual(conference.id, "12345678901234")
        XCTAssertEqual(transport.sentRequests.count, 1)
        XCTAssertEqual(transport.sentRequests[0].value(forHTTPHeaderField: "Authorization"), "OAuth old-token")
        XCTAssertEqual(transport.sentRequests[0].jsonBody["waiting_room_level"] as? String, "ADMINS")
    }

    func testOldTokenIsRefreshedFirst() async throws {
        let clock = TestClock()
        let store = InMemoryTokenStore(tokens(issued: clock.now))
        clock.advance(by: 91 * day)
        let transport = MockTransport([
            .json(200, try Fixture.data("oauth-token")),
            .json(201, try Fixture.data("conference-short")),
        ])

        _ = try await service(store: store, transport: transport, clock: clock).createMeeting()

        XCTAssertEqual(transport.sentRequests.map { $0.url?.host }, ["oauth.yandex.ru", "cloud-api.yandex.net"])
        XCTAssertEqual(transport.sentRequests[1].value(forHTTPHeaderField: "Authorization"), "OAuth AQAAAACy1C6ZAAAAfa6vDLuItEy8pg-iIpnDxIs")
        let saved = try XCTUnwrap(try store.load())
        XCTAssertEqual(saved.accessToken, "AQAAAACy1C6ZAAAAfa6vDLuItEy8pg-iIpnDxIs")
        XCTAssertEqual(saved.issuedAt, clock.now)
    }

    func testFailedRefreshKeepsWorkingTokenUntilItEnds() async throws {
        let clock = TestClock()
        let store = InMemoryTokenStore(tokens(issued: clock.now))
        clock.advance(by: 100 * day)
        let transport = MockTransport([
            .failure(TelemostError.offline),
            .json(201, try Fixture.data("conference-short")),
        ])

        _ = try await service(store: store, transport: transport, clock: clock).createMeeting()

        XCTAssertEqual(transport.sentRequests[1].value(forHTTPHeaderField: "Authorization"), "OAuth old-token")
        XCTAssertEqual(try store.load()?.accessToken, "old-token")
    }

    func testExpiredTokenWithRejectedRefreshNeedsSignIn() async throws {
        let clock = TestClock()
        let store = InMemoryTokenStore(tokens(issued: clock.now, lifetime: 30 * day))
        clock.advance(by: 31 * day)
        let transport = MockTransport([.json(400, try Fixture.data("oauth-error"))])
        let service = service(store: store, transport: transport, clock: clock)

        do {
            _ = try await service.createMeeting()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? TelemostError, .reauthenticationRequired)
        }
        XCTAssertNotNil(service.settings.authFailureAt)
    }

    func testUnauthorizedTriggersOneRefreshAndRetry() async throws {
        let clock = TestClock()
        let store = InMemoryTokenStore(tokens(issued: clock.now))
        let transport = MockTransport([
            .json(401, Data()),
            .json(200, try Fixture.data("oauth-token")),
            .json(201, try Fixture.data("conference-short")),
        ])

        let conference = try await service(store: store, transport: transport, clock: clock).createMeeting()

        XCTAssertEqual(conference.id, "12345678901234")
        XCTAssertEqual(transport.sentRequests.count, 3)
    }

    func testRevokedAccessNeedsSignIn() async throws {
        let clock = TestClock()
        let store = InMemoryTokenStore(tokens(issued: clock.now))
        let transport = MockTransport([
            .json(401, Data()),
            .json(400, try Fixture.data("oauth-error")),
        ])
        let service = service(store: store, transport: transport, clock: clock)
        do {
            _ = try await service.createMeeting()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? TelemostError, .reauthenticationRequired)
        }
    }

    func testNotSignedInAndNotConfigured() async throws {
        let clock = TestClock()
        let transport = MockTransport()
        do {
            _ = try await service(store: InMemoryTokenStore(), transport: transport, clock: clock).createMeeting()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? TelemostError, .notSignedIn)
        }

        var configuration = TelemostConfiguration.test
        configuration.clientID = ""
        let unconfigured = MeetingService(
            configuration: configuration,
            store: InMemoryTokenStore(tokens(issued: clock.now)),
            settings: SharedSettings(defaults: defaults),
            transport: transport
        )
        do {
            _ = try await unconfigured.createMeeting()
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? TelemostError, .notConfigured)
        }
        XCTAssertTrue(transport.sentRequests.isEmpty)
    }

    func testTimeout() async {
        do {
            _ = try await withTimeout(seconds: 0.05) {
                try await Task.sleep(nanoseconds: 2_000_000_000)
                return 1
            }
            XCTFail("expected a timeout")
        } catch {
            XCTAssertEqual(error as? TelemostError, .timeout)
        }
        let value = try? await withTimeout(seconds: 1) { 42 }
        XCTAssertEqual(value, 42)
    }

    func testNeedsRefreshRules() {
        let issued = Date(timeIntervalSince1970: 1_800_000_000)
        let year = tokens(issued: issued)
        XCTAssertFalse(TokenProvider.needsRefresh(year, at: issued.addingTimeInterval(89 * day)))
        XCTAssertTrue(TokenProvider.needsRefresh(year, at: issued.addingTimeInterval(90 * day)))

        let short = tokens(issued: issued, lifetime: 10 * day)
        XCTAssertFalse(TokenProvider.needsRefresh(short, at: issued.addingTimeInterval(4 * day)))
        XCTAssertTrue(TokenProvider.needsRefresh(short, at: issued.addingTimeInterval(5 * day)))
    }

    func testSettingsRoundTrip() {
        let settings = SharedSettings(defaults: defaults)
        XCTAssertNil(settings.waitingRoomLevel)
        settings.waitingRoomLevel = .off
        XCTAssertEqual(SharedSettings(defaults: defaults).waitingRoomLevel, .off)
        settings.waitingRoomLevel = nil
        XCTAssertNil(settings.waitingRoomLevel)

        let deviceID = settings.deviceID
        XCTAssertTrue((6...50).contains(deviceID.count))
        XCTAssertEqual(settings.deviceID, deviceID)
    }

    func testConfigurationFromInfoDictionary() {
        XCTAssertEqual(TelemostConfiguration.test.redirectKind, .customScheme("telemostcal"))
        var configuration = TelemostConfiguration.test
        configuration.redirectURI = TelemostConfiguration.verificationCodeRedirectURI
        XCTAssertEqual(configuration.redirectKind, .verificationCodePage)
    }

    func testTokenSetSurvivesEncoding() throws {
        let issued = Date(timeIntervalSince1970: 1_800_000_000)
        let original = tokens(issued: issued)
        let data = try JSONEncoder.tokens.encode(original)
        XCTAssertEqual(try JSONDecoder.tokens.decode(TokenSet.self, from: data), original)
    }
}

final class TokenStoreTests: XCTestCase {
    func testFileStoreRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("tokens.json")
        let store = AppGroupFileTokenStore(fileURL: url)
        XCTAssertNil(try store.load())
        let tokens = TokenSet(accessToken: "a", refreshToken: "r", expiresAt: Date(timeIntervalSince1970: 1_900_000_000), issuedAt: Date(timeIntervalSince1970: 1_800_000_000), scope: nil)
        try store.save(tokens)
        XCTAssertEqual(try store.load(), tokens)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        try store.delete()
        XCTAssertNil(try store.load())
    }

    func testStoreChoice() {
        let shared = TelemostConfiguration(clientID: "x", redirectURI: "telemostcal://oauth", appGroupIdentifier: "TEAM.group")
        XCTAssertTrue(shared.makeTokenStore() is KeychainTokenStore)
        let unprovisioned = TelemostConfiguration(clientID: "x", redirectURI: "telemostcal://oauth", appGroupIdentifier: "TEAM.group", keychainSharing: false)
        XCTAssertTrue(unprovisioned.makeTokenStore() is AppGroupFileTokenStore)
    }
}

final class AttentionTests: XCTestCase {
    func testWhichErrorsOpenTheApp() {
        XCTAssertTrue(TelemostError.notSignedIn.needsUserAttention)
        XCTAssertTrue(TelemostError.reauthenticationRequired.needsUserAttention)
        XCTAssertTrue(TelemostError.restrictedToOrganizations.needsUserAttention)
        XCTAssertTrue(TelemostError.notConfigured.needsUserAttention)
        XCTAssertFalse(TelemostError.offline.needsUserAttention)
        XCTAssertFalse(TelemostError.timeout.needsUserAttention)
        XCTAssertFalse(TelemostError.rateLimited.needsUserAttention)
    }

    func testCalendarErrorRoundTrip() {
        let suite = "TelemostKitTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SharedSettings(defaults: defaults)
        XCTAssertNil(settings.calendarError)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        settings.calendarError = ("Sign in", date)
        XCTAssertEqual(settings.calendarError?.message, "Sign in")
        XCTAssertEqual(settings.calendarError?.date, date)
        settings.calendarError = nil
        XCTAssertNil(settings.calendarError)
    }
}
