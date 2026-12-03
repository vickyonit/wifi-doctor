import SwiftUI
import WiFiDoctorCore

@main
struct WiFiDoctorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("WiFi Doctor", id: "main") {
            MainWindow(model: delegate.model, location: delegate.location,
                       initialPage: delegate.initialPage)
        }
        .defaultSize(width: 860, height: 620)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About WiFi Doctor") { AppInfo.showAbout() }
            }
        }

        MenuBarExtra {
            MenuBarMenu(model: delegate.model)
        } label: {
            MenuBarIcon(model: delegate.model)
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: AppModel
    let location = LocationPermission()
    let initialPage: Page

    /// Flags for screenshots and demos:
    ///   --simulate slow             show the slow connection from the blog post
    ///   --appearance light|dark
    ///   --page overview|connection|networks|speed
    ///   --show-fix                  open the fix guide for the main problem
    ///   --test-now                  start a speed test on launch
    override init() {
        let args = CommandLine.arguments
        func value(after flag: String) -> String? {
            args.firstIndex(of: flag).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        }
        model = AppModel(simulation: value(after: "--simulate") == "slow" ? .slow : nil)
        initialPage = value(after: "--page").flatMap(Page.init(rawValue:)) ?? .overview
        super.init()
        if args.contains("--show-fix") { model.pendingFix = model.diagnosis?.primary?.kind }
        if args.contains("--test-now") { model.runSpeedTest() }
        switch value(after: "--appearance") {
        case "light": NSApplication.shared.appearance = NSAppearance(named: .aqua)
        case "dark": NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
    }

    /// Closing the window keeps WiFi Doctor in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
