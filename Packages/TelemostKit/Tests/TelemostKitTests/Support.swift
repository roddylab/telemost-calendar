import Foundation
import XCTest
@testable import TelemostKit

/// Answers requests from a queue and remembers what was sent.
final class MockTransport: HTTPTransport, @unchecked Sendable {
    enum Reply {
        case json(Int, Data)
        case failure(Error)
    }

    private let lock = NSLock()
    private var replies: [Reply]
    private(set) var requests: [URLRequest] = []

    init(_ replies: [Reply] = []) {
        self.replies = replies
    }

    func enqueue(_ reply: Reply) {
        lock.withLock { replies.append(reply) }
    }

    var sentRequests: [URLRequest] {
        lock.withLock { requests }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let reply: Reply? = lock.withLock {
            requests.append(request)
            return replies.isEmpty ? nil : replies.removeFirst()
        }
        switch reply {
        case .json(let status, let data)?:
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            return (data, response)
        case .failure(let error)?:
            throw error
        case nil:
            XCTFail("Unexpected request to \(request.url?.absoluteString ?? "?")")
            throw TelemostError.invalidResponse
        }
    }
}

enum Fixture {
    static func data(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }
}

extension TelemostConfiguration {
    static let test = TelemostConfiguration(
        clientID: "test-client-id",
        redirectURI: "telemostcal://oauth",
        appGroupIdentifier: ""
    )
}

extension URLRequest {
    /// Form fields of an `application/x-www-form-urlencoded` body.
    var formFields: [String: String] {
        guard let body = httpBody, let string = String(data: body, encoding: .utf8) else { return [:] }
        var fields: [String: String] = [:]
        for pair in string.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            fields[parts[0].removingPercentEncoding ?? parts[0]] = parts[1].removingPercentEncoding ?? parts[1]
        }
        return fields
    }

    var jsonBody: [String: Any] {
        guard let body = httpBody,
              let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return [:] }
        return object
    }
}

/// Fixed clock for token lifetimes.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ date: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
        current = date
    }

    var now: Date { lock.withLock { current } }

    func advance(by interval: TimeInterval) {
        lock.withLock { current = current.addingTimeInterval(interval) }
    }
}
