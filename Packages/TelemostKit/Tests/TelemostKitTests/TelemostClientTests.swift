import Foundation
import XCTest
@testable import TelemostKit

final class TelemostClientTests: XCTestCase {
    private func client(_ replies: [MockTransport.Reply]) -> (TelemostClient, MockTransport) {
        let transport = MockTransport(replies)
        return (TelemostClient(transport: transport), transport)
    }

    func testCreateConferenceRequest() async throws {
        let (client, transport) = client([.json(201, try Fixture.data("conference-short"))])
        let conference = try await client.createConference(
            ConferenceRequest(waitingRoomLevel: .guests),
            accessToken: "token-1"
        )
        XCTAssertEqual(conference.id, "12345678901234")
        XCTAssertEqual(conference.joinURL.absoluteString, "https://telemost.yandex.ru/j/12345678901234")
        XCTAssertNil(conference.sipURL)

        let request = try XCTUnwrap(transport.sentRequests.first)
        XCTAssertEqual(request.url?.absoluteString, "https://cloud-api.yandex.net/v1/telemost-api/conferences")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "OAuth token-1")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.jsonBody["waiting_room_level"] as? String, "ORGANIZATION")
        XCTAssertNil(request.jsonBody["access_level"], "access_level is deprecated")
    }

    func testOrganizationDefaultSendsEmptyBody() async throws {
        let (client, transport) = client([.json(201, try Fixture.data("conference-short"))])
        _ = try await client.createConference(ConferenceRequest(), accessToken: "token-1")
        XCTAssertTrue(try XCTUnwrap(transport.sentRequests.first).jsonBody.isEmpty)
    }

    func testSIPFieldsAndLiveStream() async throws {
        let (client, _) = client([
            .json(201, try Fixture.data("conference-sip")),
            .json(201, try Fixture.data("conference-live-stream")),
        ])
        let sip = try await client.createConference(ConferenceRequest(), accessToken: "t")
        XCTAssertEqual(sip.sipURIMeeting, "sip:12345678901234@telemost.yandex.ru")
        XCTAssertEqual(sip.sipURL?.absoluteString, "sip:12345678901234@telemost.yandex.ru")
        XCTAssertEqual(sip.sipID, "12345678901234")

        let live = try await client.createConference(ConferenceRequest(), accessToken: "t")
        XCTAssertEqual(live.liveStreamWatchURL?.absoluteString, "https://telemost.yandex.ru/live/123456789abcdef0123456789abcdef0")
    }

    func testBareSIPAddressGetsScheme() {
        let conference = Conference(
            id: "1",
            joinURL: URL(string: "https://telemost.yandex.ru/j/1")!,
            sipURIMeeting: "1@telemost.yandex.ru"
        )
        XCTAssertEqual(conference.sipURL?.absoluteString, "sip:1@telemost.yandex.ru")
    }

    func testErrorMapping() async throws {
        let cases: [(MockTransport.Reply, TelemostError)] = [
            (.json(403, try Fixture.data("error-restricted")), .restrictedToOrganizations),
            (.json(403, try Fixture.data("error-forbidden")), .accessDenied(message: "Access forbidden")),
            (.json(401, Data("{}".utf8)), .reauthenticationRequired),
            (.json(429, Data()), .rateLimited),
            (.json(500, Data("oops".utf8)), .server(status: 500, code: nil, message: nil)),
            (.json(201, Data("{\"id\":\"1\"}".utf8)), .invalidResponse),
            (.failure(TelemostError.offline), .offline),
        ]
        for (reply, expected) in cases {
            let (client, _) = client([reply])
            do {
                _ = try await client.createConference(ConferenceRequest(), accessToken: "t")
                XCTFail("expected \(expected)")
            } catch {
                XCTAssertEqual(error as? TelemostError, expected)
            }
        }
    }

    func testRejectsNonHTTPSJoinURL() {
        let data = Data(#"{"id":"1","join_url":"javascript:alert(1)"}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(Conference.self, from: data))
    }

    func testPresentationOrdersJoinLinkFirst() throws {
        let conference = try JSONDecoder().decode(Conference.self, from: try Fixture.data("conference-sip"))
        let presentation = ConferencePresentation(conference: conference)
        XCTAssertEqual(presentation.links.map(\.url.absoluteString), [
            "https://telemost.yandex.ru/j/12345678901234",
            "sip:12345678901234@telemost.yandex.ru",
        ])
        XCTAssertNil(presentation.links.first?.title)
        XCTAssertEqual(presentation.details?.contains("12345678901234"), true)
    }

    func testAccountLabel() async throws {
        let transport = MockTransport([.json(200, try Fixture.data("login-info")), .json(401, Data())])
        let account = await YandexAccount.fetch(accessToken: "t", configuration: .test, transport: transport)
        XCTAssertEqual(account?.label, "Ivan Ivanov")
        XCTAssertEqual(transport.sentRequests.first?.url?.absoluteString, "https://login.yandex.ru/info?format=json")
        let missing = await YandexAccount.fetch(accessToken: "t", configuration: .test, transport: transport)
        XCTAssertNil(missing)
    }

    func testErrorTextsAreLocalized() {
        let message = TelemostError.restrictedToOrganizations.fullMessage
        XCTAssertTrue(message.contains("360"), message)
        XCTAssertTrue(TelemostError.reauthenticationRequired.requiresSignIn)
        XCTAssertFalse(TelemostError.offline.requiresSignIn)
    }
}
