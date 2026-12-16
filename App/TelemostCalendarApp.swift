import AppKit
import SwiftUI

@main
struct TelemostCalendarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window(AppInfo.name, id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(width: 520)
                .fixedSize(horizontal: false, vertical: true)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About \(AppInfo.name)") { AboutPanel.show() }
            }
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) {
                Link("Source Code on GitHub", destination: AppLinks.repository)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        #if DEBUG
        DebugTools.runIfRequested()
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

enum AppInfo {
    /// The localized name from InfoPlist.xcstrings, the same one Finder and the Dock show.
    static let name: String =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Telemost"
}

enum AppLinks {
    static let repository = URL(string: "https://github.com/roddylab/telemost-calendar")!
}

enum AboutPanel {
    @MainActor
    static func show() {
        let credits = NSMutableAttributedString(
            string: String(localized: "Unofficial app, not affiliated with Yandex. Yandex and Telemost are trademarks of their owners.") + "\n\n",
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)]
        )
        credits.append(NSAttributedString(
            string: AppLinks.repository.absoluteString,
            attributes: [
                .link: AppLinks.repository,
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            ]
        ))
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        credits.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: credits.length))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }
}
