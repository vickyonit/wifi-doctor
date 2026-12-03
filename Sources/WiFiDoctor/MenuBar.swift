import SwiftUI
import WiFiDoctorCore

/// The app icon's mark (Wi-Fi arcs over a heartbeat line) as a monochrome
/// template, so it matches the app and isn't mistaken for the system Wi-Fi menu.
/// A dot means something needs attention.
struct MenuBarIcon: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Image(nsImage: Self.image(attention: (model.diagnosis?.overall ?? .good) != .good))
            .accessibilityLabel(model.diagnosis?.overall.headline ?? "WiFi Doctor")
    }

    /// Same layout as the app icon (scripts/make-icon.swift): the arcs at 360 pt
    /// centred at y 590 and the pulse at 190 pt centred at y 330, scaled so the
    /// whole mark fits the menu bar's 18 pt height.
    static func image(attention: Bool) -> NSImage {
        func symbol(_ name: String, _ points: CGFloat) -> NSImage {
            NSImage(systemSymbolName: name, accessibilityDescription: nil)!
                .withSymbolConfiguration(.init(pointSize: points, weight: .bold))!
        }
        let size = NSSize(width: 20, height: 18)
        // Measure the mark at icon scale, then fit it.
        let big = (arcs: symbol("wifi", 360), pulse: symbol("waveform.path.ecg", 190))
        let top = 590 + big.arcs.size.height / 2, bottom = 330 - big.pulse.size.height / 2
        let k = size.height / (top - bottom)
        let arcs = symbol("wifi", 360 * k), pulse = symbol("waveform.path.ecg", 190 * k)
        func place(_ img: NSImage, centreY: CGFloat) {
            img.draw(in: NSRect(x: (size.width - img.size.width) / 2, y: (centreY - bottom) * k - img.size.height / 2,
                                width: img.size.width, height: img.size.height))
        }
        let image = NSImage(size: size, flipped: false) { _ in
            place(arcs, centreY: 590)
            place(pulse, centreY: 330)
            if attention {
                NSBezierPath(ovalIn: NSRect(x: size.width - 5, y: size.height - 5, width: 5, height: 5)).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "WiFi Doctor"
        return image
    }
}
