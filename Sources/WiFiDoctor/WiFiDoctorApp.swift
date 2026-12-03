import SwiftUI
import WiFiDoctorCore

@main
struct WiFiDoctorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            PopoverView(model: delegate.model, location: delegate.location)
        } label: {
            MenuBarIcon(model: delegate.model)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: AppModel
    let location = LocationPermission()
    private var window: NSWindow?

    /// Flags for screenshots, demos and checks:
    ///   --simulate slow|crowded|weak|security|capped|band|good
    ///                               example readings (slow is the blog post's)
    ///   --appearance light|dark
    ///   --window                    also show the popup's content in a normal window
    ///   --route fix|connection|networks|speed
    ///   --test-now                  start a speed test on launch
    ///   --log                       print actions (opened URLs) to stdout
    override init() {
        let args = CommandLine.arguments
        model = AppModel(simulation: Self.value(after: "--simulate").flatMap(Simulation.named))
        super.init()
        switch Self.value(after: "--route") {
        case "fix": if let kind = model.diagnosis?.primary?.kind { model.startFix(kind) }
        case "connection": model.route = .connection
        case "networks": model.route = .networks
        case "speed": model.route = .speed
        default: break
        }
        if args.contains("--test-now") { model.runSpeedTest() }
    }

    static func value(after flag: String) -> String? {
        let args = CommandLine.arguments
        return args.firstIndex(of: flag).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        switch Self.value(after: "--appearance") {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        guard CommandLine.arguments.contains("--window") else { return }
        let window = NSWindow(contentRect: NSRect(x: 300, y: 200, width: 380, height: 600),
                              styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // A hosting controller resizes the window as the content changes, like the popup does.
        window.contentViewController = NSHostingController(rootView: PopoverView(model: model, location: location))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }
}
