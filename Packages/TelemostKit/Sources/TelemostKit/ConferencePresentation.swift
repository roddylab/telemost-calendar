import Foundation

/// What the extension hands to Calendar for a meeting, without EventKit types so it can be tested.
public struct ConferencePresentation: Sendable, Equatable {
    public struct Link: Sendable, Equatable {
        public let title: String?
        public let url: URL
    }

    public let title: String
    /// The join link first, then the SIP address.
    public let links: [Link]
    public let details: String?

    public init(conference: Conference) {
        title = L10n.string("conference.title", "Yandex Telemost")
        var links = [Link(title: nil, url: conference.joinURL)]
        if let sip = conference.sipURL {
            links.append(Link(title: L10n.string("conference.sipLinkTitle", "Join via SIP"), url: sip))
        }
        self.links = links

        if let sipID = conference.sipID {
            let format = L10n.string("conference.sipDetails", "SIP meeting ID: %@")
            details = String(format: format, sipID)
        } else {
            details = nil
        }
    }

    /// Title of the item in Calendar's video call menu: the service the meeting will be on.
    public static var roomTypeTitle: String {
        L10n.string("roomType.title", "Yandex Telemost")
    }

    public static let roomTypeIdentifier = "telemost"
}
