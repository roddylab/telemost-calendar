import Foundation

/// Who joins the meeting directly and who waits in the waiting room (`waiting_room_level`).
///
/// The older `access_level` field is deprecated in the API and means the same thing,
/// so the app sends only `waiting_room_level`.
public enum WaitingRoomLevel: String, Codable, Sendable, CaseIterable, Identifiable {
    /// `PUBLIC`: no waiting room, everyone with the link joins at once.
    case off = "PUBLIC"
    /// `ORGANIZATION`: employees join at once, guests wait.
    case guests = "ORGANIZATION"
    /// `ADMINS`: everyone except the organizer and co-hosts waits.
    case everyoneExceptHosts = "ADMINS"

    public var id: String { rawValue }
}

/// Body of `POST /conferences`.
public struct ConferenceRequest: Encodable, Sendable, Equatable {
    /// `nil` leaves the organization's default.
    public var waitingRoomLevel: WaitingRoomLevel?

    public init(waitingRoomLevel: WaitingRoomLevel? = nil) {
        self.waitingRoomLevel = waitingRoomLevel
    }

    enum CodingKeys: String, CodingKey {
        case waitingRoomLevel = "waiting_room_level"
    }
}

/// A created meeting (`ConferenceShort` in the API specification).
public struct Conference: Decodable, Sendable, Equatable {
    public let id: String
    public let joinURL: URL
    public let sipURIMeeting: String?
    public let sipURITelemost: String?
    public let sipID: String?
    public let liveStreamWatchURL: URL?

    public init(
        id: String,
        joinURL: URL,
        sipURIMeeting: String? = nil,
        sipURITelemost: String? = nil,
        sipID: String? = nil,
        liveStreamWatchURL: URL? = nil
    ) {
        self.id = id
        self.joinURL = joinURL
        self.sipURIMeeting = sipURIMeeting
        self.sipURITelemost = sipURITelemost
        self.sipID = sipID
        self.liveStreamWatchURL = liveStreamWatchURL
    }

    enum CodingKeys: String, CodingKey {
        case id
        case joinURL = "join_url"
        case sipURIMeeting = "sip_uri_meeting"
        case sipURITelemost = "sip_uri_telemost"
        case sipID = "sip_id"
        case liveStream = "live_stream"
    }

    enum LiveStreamKeys: String, CodingKey {
        case watchURL = "watch_url"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        let join = try container.decode(String.self, forKey: .joinURL)
        guard let url = URL(string: join), url.scheme?.lowercased() == "https" else {
            throw DecodingError.dataCorruptedError(forKey: .joinURL, in: container, debugDescription: "join_url is not an https URL")
        }
        joinURL = url
        sipURIMeeting = try container.decodeIfPresent(String.self, forKey: .sipURIMeeting).nonEmpty
        sipURITelemost = try container.decodeIfPresent(String.self, forKey: .sipURITelemost).nonEmpty
        sipID = try container.decodeIfPresent(String.self, forKey: .sipID).nonEmpty
        if container.contains(.liveStream) {
            let stream = try container.nestedContainer(keyedBy: LiveStreamKeys.self, forKey: .liveStream)
            liveStreamWatchURL = try stream.decodeIfPresent(String.self, forKey: .watchURL).flatMap(URL.init(string:))
        } else {
            liveStreamWatchURL = nil
        }
    }

    /// SIP address as a URL, with the `sip:` scheme added when the API returns a bare address.
    public var sipURL: URL? {
        guard let sip = sipURIMeeting else { return nil }
        let value = sip.lowercased().hasPrefix("sip:") || sip.lowercased().hasPrefix("sips:") ? sip : "sip:\(sip)"
        return URL(string: value)
    }
}

/// Client of the Telemost API: https://yandex.ru/dev/telemost/doc/ru/
public struct TelemostClient: Sendable {
    private let baseURL: URL
    private let transport: any HTTPTransport

    public init(baseURL: URL = TelemostConfiguration.defaultAPIBaseURL, transport: any HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.transport = transport
    }

    /// `POST /conferences`. A 401 comes back as `.reauthenticationRequired`.
    public func createConference(_ body: ConferenceRequest, accessToken: String) async throws -> Conference {
        var request = URLRequest(url: baseURL.appendingPathComponent("conferences"))
        request.httpMethod = "POST"
        request.setValue("OAuth \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await transport.send(request)
        switch response.statusCode {
        case 200, 201:
            do {
                return try JSONDecoder().decode(Conference.self, from: data)
            } catch {
                throw TelemostError.invalidResponse
            }
        default:
            throw Self.error(status: response.statusCode, body: data)
        }
    }

    static func error(status: Int, body data: Data) -> TelemostError {
        let body = ErrorBody.parse(data)
        let message = body?.message ?? body?.description
        switch (status, body?.error) {
        case (_, "ApiRestrictedToOrganizations"?):
            return .restrictedToOrganizations
        case (401, _):
            return .reauthenticationRequired
        case (403, _):
            return .accessDenied(message: message)
        case (429, _):
            return .rateLimited
        default:
            return .server(status: status, code: body?.error, message: message)
        }
    }
}

extension Optional where Wrapped == String {
    var nonEmpty: String? {
        guard let value = self?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}
