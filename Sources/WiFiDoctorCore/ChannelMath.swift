import Foundation

/// Which slice of the radio spectrum a channel occupies, and which channels collide.
public enum ChannelMath {
    // 5 GHz channels bond into fixed groups. A wide channel uses the whole group
    // that contains its primary channel.
    static let fiveGHz40: [[Int]] = [
        [36, 40], [44, 48], [52, 56], [60, 64], [100, 104], [108, 112],
        [116, 120], [124, 128], [132, 136], [140, 144], [149, 153], [157, 161],
    ]
    static let fiveGHz80: [[Int]] = [
        [36, 40, 44, 48], [52, 56, 60, 64], [100, 104, 108, 112],
        [116, 120, 124, 128], [132, 136, 140, 144], [149, 153, 157, 161],
    ]
    static let fiveGHz160: [[Int]] = [
        [36, 40, 44, 48, 52, 56, 60, 64], [100, 104, 108, 112, 116, 120, 124, 128],
    ]
    static let fiveGHz20: [Int] = [36, 40, 44, 48, 52, 56, 60, 64,
                                   100, 104, 108, 112, 116, 120, 124, 128,
                                   132, 136, 140, 144, 149, 153, 157, 161, 165]

    static func centreMHz(_ number: Int, _ band: Band) -> Double? {
        switch band {
        case .ghz2_4:
            if number == 14 { return 2484 }
            return (1...13).contains(number) ? 2407 + 5 * Double(number) : nil
        case .ghz5: return 5000 + 5 * Double(number)
        case .ghz6: return 5950 + 5 * Double(number)
        case .unknown: return nil
        }
    }

    /// The 20 MHz channels a channel of this width actually uses (5 and 6 GHz).
    public static func memberChannels(of c: Channel) -> [Int] {
        switch c.band {
        case .ghz5:
            let groups: [[Int]]
            switch c.widthMHz {
            case 40: groups = fiveGHz40
            case 80: groups = fiveGHz80
            case 160: groups = fiveGHz160
            default: return [c.number]
            }
            return groups.first { $0.contains(c.number) } ?? [c.number]
        case .ghz6:
            // 6 GHz channels are 1, 5, 9, ...; groups are aligned blocks of 2, 4 or 8.
            let size = max(1, c.widthMHz / 20)
            let index = (c.number - 1) / 4
            let start = (index / size) * size
            return (0..<size).map { 1 + 4 * (start + $0) }
        default:
            return [c.number]
        }
    }

    /// The frequency range, in MHz, the channel occupies.
    public static func span(of c: Channel) -> ClosedRange<Double>? {
        switch c.band {
        case .ghz2_4:
            guard let f = centreMHz(c.number, .ghz2_4) else { return nil }
            // A 2.4 GHz signal is about 22 MHz wide. A 40 MHz one may extend
            // either side and a scan doesn't say which, so assume both.
            return c.widthMHz >= 40 ? (f - 31)...(f + 31) : (f - 11)...(f + 11)
        case .ghz5, .ghz6:
            let freqs = memberChannels(of: c).compactMap { centreMHz($0, c.band) }
            guard let lo = freqs.min(), let hi = freqs.max() else { return nil }
            return (lo - 10)...(hi + 10)
        case .unknown:
            return nil
        }
    }

    /// True when two channels share any spectrum, so the networks take turns.
    public static func overlaps(_ a: Channel, _ b: Channel) -> Bool {
        guard a.band == b.band, let x = span(of: a), let y = span(of: b) else { return false }
        return x.lowerBound < y.upperBound && y.lowerBound < x.upperBound
    }

    /// 5 GHz channels 52 to 144 are shared with radar. Routers must listen before
    /// using them, and many devices (including some mesh units) cannot use them.
    public static func isRadarShared(_ c: Channel) -> Bool {
        c.band == .ghz5 && (52...144).contains(c.number)
    }

    /// Channels worth considering in a band, at the width the network uses.
    public static func candidates(band: Band, widthMHz: Int) -> [Channel] {
        switch band {
        case .ghz2_4:
            // Only 1, 6 and 11 don't overlap each other; 20 MHz is the sane width here.
            return [1, 6, 11].map { Channel(number: $0, band: .ghz2_4, widthMHz: 20) }
        case .ghz5:
            let primaries: [Int]
            switch widthMHz {
            case 160: primaries = fiveGHz160.map { $0[0] }
            case 80: primaries = fiveGHz80.map { $0[0] }
            case 40: primaries = fiveGHz40.map { $0[0] }
            default: primaries = fiveGHz20
            }
            let width = [20, 40, 80, 160].contains(widthMHz) ? widthMHz : 20
            return primaries.map { Channel(number: $0, band: .ghz5, widthMHz: width) }
        case .ghz6, .unknown:
            return []
        }
    }
}
