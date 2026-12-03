import SwiftUI
import WiFiDoctorCore

/// A native menu: status line, the one action that matters, and the way into the app.
struct MenuBarMenu: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let diagnosis = model.diagnosis {
            Text(diagnosis.overall.headline)
            Text(diagnosis.primary?.title ?? "No problems found")
            Divider()
            if let primary = diagnosis.primary {
                Button("Fix This…") { openMain(fix: primary.kind) }
            }
        } else {
            Text("Wi‑Fi is off or not connected")
            Divider()
        }
        Button("Open WiFi Doctor") { openMain(fix: nil) }
            .keyboardShortcut("o")
        Button(model.testing ? "Speed Test Running…" : "Run Speed Test") { model.runSpeedTest() }
            .disabled(model.testing || model.reading == nil)
        Divider()
        Button("About WiFi Doctor") { AppInfo.showAbout() }
        Button("Quit WiFi Doctor") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func openMain(fix: FindingKind?) {
        model.pendingFix = fix
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// A stethoscope, so it isn't mistaken for the system Wi-Fi menu. A dot means
/// something needs attention.
struct MenuBarIcon: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Image(nsImage: Self.image(attention: (model.diagnosis?.overall ?? .good) != .good))
            .accessibilityLabel(model.diagnosis?.overall.headline ?? "WiFi Doctor")
    }

    static func image(attention: Bool) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        let base = NSImage(systemSymbolName: "stethoscope", accessibilityDescription: "WiFi Doctor")!
            .withSymbolConfiguration(config)!
        guard attention else {
            base.isTemplate = true
            return base
        }
        let size = NSSize(width: base.size.width + 3, height: base.size.height)
        let image = NSImage(size: size, flipped: false) { _ in
            base.draw(in: NSRect(origin: .zero, size: base.size))
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: size.width - 6, y: size.height - 6, width: 6, height: 6)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
