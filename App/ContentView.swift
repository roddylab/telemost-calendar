import SwiftUI
import TelemostKit

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Header()
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 8)

            Form {
                if let calendarError = model.calendarError {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Calendar could not add a Telemost link", systemImage: "calendar.badge.exclamationmark")
                                .font(.headline)
                                .foregroundStyle(.orange)
                            Text(calendarError)
                            HStack {
                                Spacer()
                                Button("Dismiss") { model.dismissCalendarError() }
                            }
                        }
                    }
                }

                switch model.phase {
                case .signedIn:
                    SignedInSections()
                case .signedOut, .signingIn, .awaitingCode:
                    SignedOutSections()
                }

                if let message = model.errorMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }

                #if DEBUG
                Section("Debug") {
                    Toggle("Test link without Yandex", isOn: $model.debugFakeConference)
                }
                #endif
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
        }
        .onOpenURL { model.handleOpenURL($0) }
    }
}

private struct Header: View {
    /// Read from the bundle itself: `NSApp.applicationIconImage` comes from the system icon cache,
    /// which can keep showing an older icon after an update until macOS refreshes it.
    @MainActor private static let icon: NSImage = croppedToBody(
        Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap(NSImage.init(contentsOf:))
            ?? NSApp.applicationIconImage
    )

    /// The macOS icon grid leaves 100 of 1024 points empty around the rounded square;
    /// in the header only the square itself is shown.
    private static func croppedToBody(_ image: NSImage) -> NSImage {
        let inset: CGFloat = 100.0 / 1024.0
        let source = NSRect(
            x: image.size.width * inset,
            y: image.size.height * inset,
            width: image.size.width * (1 - 2 * inset),
            height: image.size.height * (1 - 2 * inset)
        )
        return NSImage(size: NSSize(width: 256, height: 256), flipped: false) { rect in
            image.draw(in: rect, from: source, operation: .sourceOver, fraction: 1)
            return true
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: Self.icon)
                .resizable()
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text("Telemost for Calendar")
                    .font(.title2.weight(.semibold))
                Text("Unofficial app, not affiliated with Yandex.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct SignedOutSections: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Section {
            if model.signInExpired {
                Label("Your sign-in has expired or access was revoked. Sign in again.", systemImage: "person.crop.circle.badge.exclamationmark")
                    .foregroundStyle(.orange)
            }
            Text("Sign in with Yandex so that Calendar can add Telemost links to events.")
            Text("You need a work account of Yandex 360 for Business: Telemost does not create meetings through its API for personal Yandex accounts.")
                .font(.callout)
                .foregroundStyle(.secondary)

            if !model.isConfigured {
                Label(TelemostError.notConfigured.fullMessage, systemImage: "wrench.and.screwdriver")
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
            }

            HStack {
                Spacer()
                switch model.phase {
                case .signingIn:
                    ProgressView().controlSize(.small)
                    Text("Waiting for Yandex…").foregroundStyle(.secondary)
                    Button("Cancel") { model.cancelSignIn() }
                case .awaitingCode:
                    EmptyView()
                default:
                    Button {
                        Task { await model.signIn() }
                    } label: {
                        Text("Sign in with Yandex").padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.isConfigured)
                }
            }
        }

        if model.phase == .awaitingCode {
            Section {
                Text("Yandex has opened in the browser. Allow access, then paste the code from the page here.")
                TextField("Confirmation code", text: $model.code)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await model.submitCode() } }
                HStack {
                    Button("Open the page again") { model.reopenSignInPage() }
                    Spacer()
                    Button("Cancel") { model.cancelSignIn() }
                    Button("Continue") { Task { await model.submitCode() } }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.code.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

private struct SignedInSections: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Section {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.title3)
                if let name = model.accountName {
                    Text("Signed in as \(name)")
                } else {
                    Text("Signed in")
                }
                Spacer()
                Button("Sign Out") { Task { await model.signOut() } }
            }
        }

        Section {
            Picker("Waiting room", selection: $model.waitingRoom) {
                ForEach(AppModel.WaitingRoomChoice.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
        } header: {
            Text("New meetings")
        } footer: {
            Text("Calendar reads this setting every time you choose Yandex Telemost.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }

        Section("How to use") {
            Text("In Calendar, create an event, click the Location or Video Call field and choose Yandex Telemost. The event gets a new meeting link.")
            HStack {
                Button("Open Calendar") { model.openCalendar() }
                Spacer()
                if model.isCreatingMeeting {
                    ProgressView().controlSize(.small)
                }
                Button("Create Test Meeting") { Task { await model.createTestMeeting() } }
                    .disabled(model.isCreatingMeeting)
            }
            if let meeting = model.lastMeeting {
                HStack {
                    Link(meeting.joinURL.absoluteString, destination: meeting.joinURL)
                        .textSelection(.enabled)
                    Spacer()
                    Button("Copy Link") { model.copyLastMeetingLink() }
                }
            }
        }

        Section {
            Link("Manage access in your Yandex account", destination: AppLinks.yandexAccess)
                .font(.callout)
        }
    }
}

extension AppModel.WaitingRoomChoice {
    var title: LocalizedStringKey {
        switch self {
        case .organizationDefault:
            return "As set by the organization"
        case .level(.off):
            return "Off: everyone joins at once"
        case .level(.guests):
            return "For guests: employees join at once"
        case .level(.everyoneExceptHosts):
            return "For everyone except organizers"
        }
    }
}
