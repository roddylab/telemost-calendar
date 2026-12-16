import Foundation

/// Settings in the app group: the app writes them, the extension reads them on every call.
public final class SharedSettings: @unchecked Sendable {
    // UserDefaults is thread-safe; the class only forwards to it.
    private let defaults: UserDefaults

    enum Key {
        static let waitingRoomLevel = "waitingRoomLevel"
        static let deviceID = "deviceID"
        static let accountName = "accountName"
        static let authFailureAt = "authFailureAt"
        static let debugFakeConference = "debugFakeConference"
        static let calendarErrorMessage = "calendarErrorMessage"
        static let calendarErrorAt = "calendarErrorAt"
    }

    /// The app's own URL scheme: the extension opens it when Calendar could not get a meeting
    /// for a reason only the user can fix. Different from the OAuth redirect scheme on purpose.
    public static let attentionURL = URL(string: "telemostcalendar://calendar-error")!

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The app group's defaults; plain `UserDefaults.standard` in builds without an app group.
    public convenience init(appGroupIdentifier: String) {
        let defaults = appGroupIdentifier.isEmpty ? nil : UserDefaults(suiteName: appGroupIdentifier)
        self.init(defaults: defaults ?? .standard)
    }

    /// `nil`: the organization's default.
    public var waitingRoomLevel: WaitingRoomLevel? {
        get { defaults.string(forKey: Key.waitingRoomLevel).flatMap(WaitingRoomLevel.init(rawValue:)) }
        set { defaults.set(newValue?.rawValue, forKey: Key.waitingRoomLevel) }
    }

    /// One identifier per Mac for Yandex's list of signed-in devices (6 to 50 printable ASCII characters).
    public var deviceID: String {
        if let existing = defaults.string(forKey: Key.deviceID), (6...50).contains(existing.count) {
            return existing
        }
        let fresh = UUID().uuidString
        defaults.set(fresh, forKey: Key.deviceID)
        return fresh
    }

    /// Login or name shown in the app, when the token may read it.
    public var accountName: String? {
        get { defaults.string(forKey: Key.accountName) }
        set { defaults.set(newValue, forKey: Key.accountName) }
    }

    /// Set by the extension when Yandex no longer accepts the sign-in, so the app can say why.
    public var authFailureAt: Date? {
        get { defaults.object(forKey: Key.authFailureAt) as? Date }
        set { defaults.set(newValue, forKey: Key.authFailureAt) }
    }

    /// What went wrong the last time Calendar asked for a meeting, for the app to explain.
    public var calendarError: (message: String, date: Date)? {
        get {
            guard let message = defaults.string(forKey: Key.calendarErrorMessage),
                  let date = defaults.object(forKey: Key.calendarErrorAt) as? Date else { return nil }
            return (message, date)
        }
        set {
            defaults.set(newValue?.message, forKey: Key.calendarErrorMessage)
            defaults.set(newValue?.date, forKey: Key.calendarErrorAt)
        }
    }

    /// Debug builds only: the extension answers with a fixed test link without calling Yandex.
    public var debugFakeConference: Bool {
        get { defaults.bool(forKey: Key.debugFakeConference) }
        set { defaults.set(newValue, forKey: Key.debugFakeConference) }
    }
}
