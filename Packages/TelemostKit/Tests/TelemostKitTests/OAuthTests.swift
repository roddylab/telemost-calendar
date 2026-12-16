import Foundation
import XCTest
@testable import TelemostKit

final class PKCETests: XCTestCase {
    func testChallengeMatchesRFC7636Example() {
        // RFC 7636, appendix B.
        let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        XCTAssertEqual(pkce.challenge, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testGeneratedVerifierIsURLSafeAndLongEnough() {
        let pkce = PKCE.generate()
        XCTAssertEqual(pkce.verifier.count, 43)
        XCTAssertNil(pkce.verifier.rangeOfCharacter(from: CharacterSet(charactersIn: "+/=")))
        XCTAssertNotEqual(PKCE.generate().verifier, pkce.verifier)
    }
}

final class OAuthClientTests: XCTestCase {
    func testAuthorizationURLCarriesPKCEAndDevice() throws {
        let client = OAuthClient(configuration: .test, transport: MockTransport())
        let request = try client.makeAuthorizationRequest(
            deviceID: "device-123456",
            deviceName: "MacBook Pro",
            pkce: PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
            state: "state+1"
        )
        let components = try XCTUnwrap(URLComponents(url: request.url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.host, "oauth.yandex.ru")
        XCTAssertEqual(components.path, "/authorize")
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items["response_type"], "code")
        XCTAssertEqual(items["client_id"], "test-client-id")
        XCTAssertEqual(items["redirect_uri"], "telemostcal://oauth")
        XCTAssertEqual(items["code_challenge"], "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        XCTAssertEqual(items["code_challenge_method"], "S256")
        XCTAssertEqual(items["device_id"], "device-123456")
        XCTAssertEqual(items["device_name"], "MacBook Pro")
        XCTAssertEqual(items["state"], "state+1")
        XCTAssertNil(items["scope"], "the token gets the rights of the registered application")
        XCTAssertNil(items["client_secret"])
        XCTAssertTrue(request.url.absoluteString.contains("state=state%2B1"))
    }

    func testAuthorizationNeedsClientID() {
        var configuration = TelemostConfiguration.test
        configuration.clientID = ""
        let client = OAuthClient(configuration: configuration, transport: MockTransport())
        XCTAssertThrowsError(try client.makeAuthorizationRequest(deviceID: "device-1", deviceName: "Mac")) {
            XCTAssertEqual($0 as? TelemostError, .notConfigured)
        }
    }

    func testCallbackParsing() throws {
        let ok = URL(string: "telemostcal://oauth?code=1234567&state=abc")!
        XCTAssertEqual(try OAuthClient.code(fromCallback: ok, expectedState: "abc"), "1234567")

        let foreign = URL(string: "telemostcal://oauth?code=1234567&state=other")!
        XCTAssertThrowsError(try OAuthClient.code(fromCallback: foreign, expectedState: "abc")) {
            XCTAssertEqual($0 as? TelemostError, .stateMismatch)
        }

        let denied = URL(string: "telemostcal://oauth?error=access_denied&state=abc")!
        XCTAssertThrowsError(try OAuthClient.code(fromCallback: denied, expectedState: "abc")) {
            XCTAssertEqual($0 as? TelemostError, .authorizationCancelled)
        }

        let blocked = URL(string: "telemostcal://oauth?error=unauthorized_client&error_description=blocked&state=abc")!
        XCTAssertThrowsError(try OAuthClient.code(fromCallback: blocked, expectedState: "abc")) {
            XCTAssertEqual($0 as? TelemostError, .oauth(code: "unauthorized_client", description: "blocked"))
        }
    }

    func testCodeExchangeSendsVerifierAndNoSecret() async throws {
        let transport = MockTransport([.json(200, try Fixture.data("oauth-token"))])
        let issued = Date(timeIntervalSince1970: 1_800_000_000)
        let client = OAuthClient(configuration: .test, transport: transport, now: { issued })
        let request = try client.makeAuthorizationRequest(deviceID: "device-123456", deviceName: "Mac")

        let tokens = try await client.exchange(code: " 1234567\n", for: request)

        XCTAssertEqual(tokens.accessToken, "AQAAAACy1C6ZAAAAfa6vDLuItEy8pg-iIpnDxIs")
        XCTAssertEqual(tokens.refreshToken?.hasPrefix("1:GN686"), true)
        XCTAssertEqual(tokens.expiresAt, issued.addingTimeInterval(31_536_000))
        XCTAssertEqual(tokens.issuedAt, issued)

        let sent = try XCTUnwrap(transport.sentRequests.first)
        XCTAssertEqual(sent.url?.absoluteString, "https://oauth.yandex.ru/token")
        XCTAssertEqual(sent.httpMethod, "POST")
        XCTAssertEqual(sent.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
        let fields = sent.formFields
        XCTAssertEqual(fields["grant_type"], "authorization_code")
        XCTAssertEqual(fields["code"], "1234567")
        XCTAssertEqual(fields["client_id"], "test-client-id")
        XCTAssertEqual(fields["code_verifier"], request.pkce.verifier)
        XCTAssertEqual(fields["device_id"], "device-123456")
        XCTAssertNil(fields["client_secret"])
    }

    func testCodeExchangeErrorIsReported() async throws {
        let transport = MockTransport([.json(400, try Fixture.data("oauth-error"))])
        let client = OAuthClient(configuration: .test, transport: transport)
        let request = try client.makeAuthorizationRequest(deviceID: "device-123456", deviceName: "Mac")
        do {
            _ = try await client.exchange(code: "0000000", for: request)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? TelemostError, .oauth(code: "invalid_grant", description: "Code has expired"))
        }
    }

    func testRefreshSendsRefreshToken() async throws {
        let transport = MockTransport([.json(200, try Fixture.data("oauth-token"))])
        let client = OAuthClient(configuration: .test, transport: transport)
        _ = try await client.refresh("1:old")
        let fields = try XCTUnwrap(transport.sentRequests.first).formFields
        XCTAssertEqual(fields["grant_type"], "refresh_token")
        XCTAssertEqual(fields["refresh_token"], "1:old")
        XCTAssertEqual(fields["client_id"], "test-client-id")
    }
}
