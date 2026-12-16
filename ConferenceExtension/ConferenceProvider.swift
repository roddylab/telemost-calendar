import AppKit
import EventKit
import Foundation
import os
import TelemostKit

/// Calendar's entry point: adds "Telemost" to the video call menu of an event and creates a meeting
/// when the user picks it. Calendar starts the extension on its own; the app need not be running.
final class ConferenceProvider: EKVirtualConferenceProvider {
    /// Calendar waits for the answer; past this, it gets a readable error instead of a spinner.
    static let timeout: TimeInterval = 15

    private static let log = Logger(subsystem: "com.roddylab.telemost-calendar", category: "extension")

    override func fetchAvailableRoomTypes(
        completionHandler: @escaping ([EKVirtualConferenceRoomTypeDescriptor]?, (any Error)?) -> Void
    ) {
        // Always offered, also before sign-in: picking it then explains how to sign in.
        let roomType = EKVirtualConferenceRoomTypeDescriptor(
            title: ConferencePresentation.roomTypeTitle,
            identifier: ConferencePresentation.roomTypeIdentifier
        )
        completionHandler([roomType], nil)
    }

    override func fetchVirtualConference(
        identifier: EKVirtualConferenceRoomTypeIdentifier,
        completionHandler: @escaping (EKVirtualConferenceDescriptor?, (any Error)?) -> Void
    ) {
        let completion = Completion(handler: completionHandler)
        let service = MeetingService.live(requestTimeout: 10)
        Self.log.info("Creating a Telemost meeting for room type \(identifier, privacy: .public)")

        // A static call, so the task does not capture the (non-Sendable) provider: Swift 6.1 rejects that.
        Task {
            await ConferenceProvider.createMeeting(using: service, completion: completion)
        }
    }

    private static func createMeeting(using service: MeetingService, completion: Completion) async {
        do {
            let conference = try await withTimeout(seconds: timeout) {
                try await ConferenceProvider.conference(using: service)
            }
            log.info("Meeting \(conference.id, privacy: .private) created")
            completion.handler(descriptor(for: conference), nil)
        } catch {
            let telemostError = error as? TelemostError
            log.error("Meeting not created: \(String(describing: telemostError ?? error), privacy: .public)")
            if let telemostError, telemostError.needsUserAttention {
                askUserToFix(telemostError, settings: service.settings)
            }
            completion.handler(nil, calendarError(error))
        }
    }

    private static func conference(using service: MeetingService) async throws -> Conference {
        #if DEBUG
        if service.settings.debugFakeConference {
            return Conference(
                id: "00000000000000",
                joinURL: URL(string: "https://telemost.yandex.ru/j/00000000000000")!,
                sipURIMeeting: "sip:00000000000000@telemost.yandex.ru",
                sipID: "00000000000000"
            )
        }
        #endif
        return try await service.createMeeting()
    }

    static func descriptor(for conference: Conference) -> EKVirtualConferenceDescriptor {
        let presentation = ConferencePresentation(conference: conference)
        return EKVirtualConferenceDescriptor(
            title: presentation.title,
            urlDescriptors: presentation.links.map {
                EKVirtualConferenceURLDescriptor(title: $0.title, url: $0.url)
            },
            conferenceDetails: presentation.details
        )
    }

    /// Calendar answers every extension error with its own "request timed out" alert and never shows
    /// our text. When the user has something to fix (sign in, use a work account), the app opens
    /// and explains it.
    private static func askUserToFix(_ error: TelemostError, settings: SharedSettings) {
        settings.calendarError = (error.fullMessage, Date())
        NSWorkspace.shared.open(SharedSettings.attentionURL)
    }

    /// The error for Calendar, with our text in case a future Calendar shows it.
    static func calendarError(_ error: any Error) -> NSError {
        let telemostError = error as? TelemostError ?? (error is CancellationError ? .timeout : .invalidResponse)
        return NSError(
            domain: "com.roddylab.telemost-calendar",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: telemostError.fullMessage]
        )
    }
}

/// Calendar's completion handler crosses into a Task; EventKit calls it once, from any thread.
private struct Completion: @unchecked Sendable {
    let handler: (EKVirtualConferenceDescriptor?, (any Error)?) -> Void
}
