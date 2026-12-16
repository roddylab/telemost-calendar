import AppKit
import SwiftUI

@main
struct TelemostCalendarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window(Text("Telemost for Calendar"), id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(width: 520)
                .fixedSize(horizontal: false, vertical: true)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Telemost for Calendar") { AboutPanel.show() }
            }
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) {
                Link("Telemost for Calendar on GitHub", destination: AppLinks.repository)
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

enum AppLinks {
    static let repository = URL(string: "https://github.com/roddylab/telemost-calendar")!
    static let troubleshooting = URL(string: "https://github.com/roddylab/telemost-calendar#неполадки")!
    static let yandexAccess = URL(string: "https://id.yandex.ru/security/devices")!
    static let business = URL(string: "https://360.yandex.ru/business/")!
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
