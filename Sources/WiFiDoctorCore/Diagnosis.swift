import Foundation

public enum Level: Int, Comparable, Sendable {
    case good = 0, fair = 1, poor = 2

    public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
}

/// The problems WiFi Doctor knows how to explain and fix.
/// Order is priority when two are equally severe: cheap, high-impact fixes first.
public enum FindingKind: String, CaseIterable, Sendable {
    case legacySecurity
    case cappedRate
    case interference
    case weakSignal
    case lowSNR
    case on24GHz
    case healthy

    var priority: Int { Self.allCases.firstIndex(of: self)! }
}

public struct Finding: Identifiable, Sendable, Equatable {
    public let kind: FindingKind
    public let level: Level
    /// The cause, in a few plain words.
    public let title: String
    /// One sentence on what it means for you.
    public let summary: String
    public var id: String { kind.rawValue }
}

public struct Diagnosis: Sendable {
    public let overall: Level
    public let signalLabel: String
    public let snrLabel: String
    /// Most important first. Never empty: a healthy link has one `.healthy` finding.
    public let findings: [Finding]

    /// The one thing to fix first, if anything needs fixing.
    public var primary: Finding? { findings.first { $0.kind != .healthy } }
}

public enum Diagnoser {
    public static func signalLevel(_ rssi: Int) -> (Level, String) {
        switch rssi {
        case (-60)...: return (.good, "Strong")
        case (-67)...: return (.good, "Good")
        case (-75)...: return (.fair, "Fair")
        default: return (.poor, "Weak")
        }
    }

    public static func snrLevel(_ snr: Int) -> (Level, String) {
        switch snr {
        case 25...: return (.good, "Comfortable")
        case 15...: return (.fair, "Tight")
        default: return (.poor, "Too low")
        }
    }

    /// A quiet room measures about -92 dBm of background noise or lower.
    static let noisyFloor = -88

    public static func diagnose(_ r: Reading) -> Diagnosis {
        let (signal, signalLabel) = signalLevel(r.rssi)
        let (snr, snrLabel) = snrLevel(r.snr)
        var findings: [Finding] = []

        if r.security.allowsLegacyCipher {
            findings.append(Finding(
                kind: .legacySecurity, level: .fair,
                title: "Router uses an old security setting",
                summary: "\(r.security.rawValue) usually comes with TKIP, which limits Wi‑Fi to 54 Mbps however close you are."))
        }

        let modernPHY = ["n", "ac", "ax", "be"].contains { r.phyMode.hasSuffix($0) }
        if r.rssi >= -67 && r.txRateMbps > 0 && r.txRateMbps <= 54 && modernPHY {
            findings.append(Finding(
                kind: .cappedRate, level: .fair,
                title: "Speed is capped at \(Int(r.txRateMbps)) Mbps",
                summary: "Your signal is good, so this should be many times higher. A router setting is usually holding it back."))
        }

        if r.noise >= noisyFloor && snr != .good {
            findings.append(Finding(
                kind: .interference, level: snr,
                title: "A nearby network is crowding yours",
                summary: "Background noise is high, so your signal is only \(r.snr) dB above it. Usually a neighbour shares your channel."))
        }

        if r.rssi < -70 {
            findings.append(Finding(
                kind: .weakSignal, level: signal,
                title: "Signal is weak where you are",
                summary: "Walls or distance are cutting the signal to \(r.rssi) dBm."))
        } else if snr == .poor && r.noise < noisyFloor {
            findings.append(Finding(
                kind: .lowSNR, level: .poor,
                title: "Signal is barely above the noise",
                summary: "Only \(r.snr) dB above the background."))
        }

        if r.channel?.band == .ghz2_4 && r.rssi >= -65 {
            findings.append(Finding(
                kind: .on24GHz, level: .fair,
                title: "You're on the slower 2.4 GHz band",
                summary: "This close to the router, 5 GHz is usually several times faster."))
        }

        findings.sort {
            $0.level != $1.level ? $0.level > $1.level : $0.kind.priority < $1.kind.priority
        }
        let overall = ([signal, snr] + findings.map(\.level)).max() ?? .good
        if findings.isEmpty {
            findings.append(Finding(
                kind: .healthy, level: .good,
                title: "No problems found",
                summary: "Strong signal, well above the noise. If things still feel slow, run a speed test: the problem may be beyond your Wi‑Fi."))
        }
        return Diagnosis(overall: overall, signalLabel: signalLabel, snrLabel: snrLabel, findings: findings)
    }
}
