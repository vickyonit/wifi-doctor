import Foundation

/// Somewhere a fix step can send the person.
public enum FixDestination: Equatable, Sendable {
    /// The router's admin page.
    case routerSettings
    /// macOS Wi-Fi settings, to join another network or band.
    case macWiFiSettings
}

/// A step-by-step guide for one finding.
public struct FixPlan: Equatable, Sendable {
    public let kind: FindingKind
    public let title: String
    public let why: String
    public let steps: [String]
    public let destination: FixDestination?
    public let caution: String?
}

/// One before/after line, for example "Above noise: 10 dB → 18 dB".
public struct Comparison: Equatable, Sendable {
    public let label: String
    public let before: String
    public let after: String
    public let improved: Bool
}

public struct FixCheck: Equatable, Sendable {
    public let resolved: Bool
    public let comparisons: [Comparison]
    public let message: String
}

public enum FixGuide {
    static let signInStep = "Sign in. If you've never changed it, the password is often printed on a sticker on the router."

    public static func plan(for finding: Finding, reading: Reading,
                            channels: ChannelReport?, routerAddress: String?) -> FixPlan? {
        let open = "Open your router's settings" + (routerAddress.map { " (\($0))" } ?? "") + "."
        switch finding.kind {
        case .legacySecurity, .cappedRate:
            return FixPlan(
                kind: finding.kind,
                title: finding.kind == .legacySecurity ? "Switch to modern security" : "Remove the speed cap",
                why: "Old TKIP encryption, or WMM turned off, forces Wi‑Fi down to 2003‑era speeds of 54 Mbps.",
                steps: [
                    open, signInStep,
                    "Find the wireless (Wi‑Fi) settings. Routers with two bands have a page for each; repeat these steps on both.",
                    "Set security to WPA2‑PSK, or WPA2/WPA3 if offered, and encryption to AES only. Avoid TKIP and TKIP/AES.",
                    "Turn WMM on if there's a checkbox for it.",
                    "Save. Wi‑Fi restarts for about a minute; your Wi‑Fi password stays the same.",
                ],
                destination: .routerSettings,
                caution: "Devices from before about 2010 may only support TKIP. If one stops connecting, change the setting back.")

        case .interference:
            let current = reading.channel
            var steps = [open, signInStep, "Find the wireless settings for the \(current?.band.rawValue ?? "same") band."]
            var caution: String? = "If the channel option is greyed out, your internet provider has locked it. Ask them to set the channel for you."
            if let s = channels?.suggestion {
                steps.append("Set the channel to \(s.channel.number) and the width to \(s.channel.widthMHz) MHz, instead of \(current.map { "\($0.number)" } ?? "the current one").")
                let alternates = alternatives(to: s, in: channels)
                if !alternates.isEmpty {
                    steps.append("If \(s.channel.number) isn't offered, use \(alternates.map(String.init).joined(separator: " or ")). If none of these are offered, leave the channel as it is.")
                }
                if s.radarShared {
                    if let alt = channels?.suggestionWithoutRadar {
                        steps.append("If you use mesh units or a device stops connecting, use channel \(alt.channel.number) instead.")
                    }
                    caution = "Channel \(s.channel.number) is shared with radar: the router listens for about a minute before using it, and some devices and mesh units can't use it. "
                        + (caution ?? "")
                }
            } else {
                steps.append("Leave the channel as it is: no channel nearby is clearly quieter. Bringing the signal closer helps more; see the steps for a weak signal.")
            }
            steps.append("Save, wait a minute for Wi‑Fi to come back, then check again.")
            return FixPlan(kind: .interference, title: "Move to a quieter channel",
                           why: "Networks on the same channel take turns to talk, so a loud neighbour slows you down.",
                           steps: steps, destination: .routerSettings, caution: caution)

        case .weakSignal, .lowSNR:
            return FixPlan(
                kind: finding.kind, title: "Get a stronger signal",
                why: "The signal fades through walls and floors. More signal means faster, steadier Wi‑Fi.",
                steps: [
                    "Move the router somewhere higher and more central, out of cabinets and away from the TV and microwave.",
                    "If you have a mesh unit or extender, put it about halfway between the router and where you sit. Next to you, it can only repeat the same weak signal.",
                    "Pair it: press WPS on the mesh unit, then on the router within two minutes. If it won't pair, reset it and try again.",
                    "Come back to where you usually sit and check again.",
                ],
                destination: nil,
                caution: nil)

        case .on24GHz:
            return FixPlan(
                kind: .on24GHz, title: "Join the 5 GHz network",
                why: "2.4 GHz reaches further but is slower and more crowded.",
                steps: [
                    "Open Wi‑Fi settings.",
                    "If your router shows two networks, often one ending in 5G, join that one.",
                    "If there's only one name, your Mac picks the band itself. Moving a little closer usually makes it switch to 5 GHz.",
                ],
                destination: .macWiFiSettings,
                caution: nil)

        case .healthy:
            return nil
        }
    }

    /// Other clearly quieter channels, in order, outside the suggestion's own block.
    static func alternatives(to suggestion: ChannelOption, in report: ChannelReport?) -> [Int] {
        guard let report, let now = report.currentCrowding, let current = report.current else { return [] }
        let taken = Set(ChannelMath.memberChannels(of: suggestion.channel))
        return report.options
            .filter { $0.crowding.score * 4 <= now.score }
            .filter { !taken.contains($0.channel.number) }
            .filter { !ChannelMath.memberChannels(of: $0.channel).contains(current.number) }
            .prefix(2)
            .map(\.channel.number)
    }

    /// Compares two readings and says whether the finding is gone.
    public static func check(_ kind: FindingKind, before: Reading, after: Reading) -> FixCheck {
        var lines = [
            Comparison(label: "Signal", before: "\(before.rssi) dBm", after: "\(after.rssi) dBm",
                       improved: after.rssi > before.rssi),
            Comparison(label: "Above noise", before: "\(before.snr) dB", after: "\(after.snr) dB",
                       improved: after.snr > before.snr),
            Comparison(label: "Link rate", before: "\(Int(before.txRateMbps)) Mbps",
                       after: "\(Int(after.txRateMbps)) Mbps", improved: after.txRateMbps > before.txRateMbps),
        ]
        if before.security != after.security {
            lines.append(Comparison(label: "Security", before: before.security.rawValue,
                                    after: after.security.rawValue,
                                    improved: !after.security.allowsLegacyCipher))
        }
        if let b = before.channel, let a = after.channel, b != a {
            lines.append(Comparison(label: "Channel", before: "\(b.number)", after: "\(a.number)", improved: true))
        }

        let resolved = !Diagnoser.diagnose(after).findings.contains { $0.kind == kind }
        let message: String
        if resolved {
            message = "Fixed. Run a speed test to see the difference."
        } else if lines.contains(where: \.improved) {
            message = "Better, but not fixed yet. Wi‑Fi can take a minute to settle after a change; check again shortly."
        } else {
            message = "No change yet. If you saved the setting, wait a minute and check again."
        }
        return FixCheck(resolved: resolved, comparisons: lines, message: message)
    }
}
