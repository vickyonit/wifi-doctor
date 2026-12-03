import Foundation

/// How busy a channel is with other people's networks.
public struct Crowding: Sendable, Equatable {
    public let count: Int
    public let loudestRSSI: Int?
    /// Sum of neighbour power in milliwatts. Louder neighbours count for far more.
    public let score: Double

    public static let clear = Crowding(count: 0, loudestRSSI: nil, score: 0)

    public init(count: Int, loudestRSSI: Int?, score: Double) {
        self.count = count
        self.loudestRSSI = loudestRSSI
        self.score = score
    }

    public var label: String {
        guard count > 0, let loudest = loudestRSSI else { return "Clear" }
        return "\(count) network\(count == 1 ? "" : "s") (loudest \(loudest) dBm)"
    }
}

public struct ChannelOption: Sendable, Equatable {
    public let channel: Channel
    public let crowding: Crowding
    public var radarShared: Bool { ChannelMath.isRadarShared(channel) }

    /// "36", or "36 (36 to 48)" for a bonded channel.
    public var rangeLabel: String {
        let members = ChannelMath.memberChannels(of: channel)
        guard members.count > 1, let first = members.first, let last = members.last else {
            return "\(channel.number)"
        }
        return "\(channel.number) (\(first) to \(last))"
    }
}

public struct ChannelReport: Sendable {
    public let current: Channel?
    public let currentCrowding: Crowding?
    /// Other people's networks, loudest first. Your own router and mesh are left out
    /// when they can be told apart.
    public let neighbours: [Neighbour]
    public let options: [ChannelOption]
    /// A clearly better channel, if there is one.
    public let suggestion: ChannelOption?
    /// The best channel outside the radar-shared range, if the suggestion is inside it.
    public let suggestionWithoutRadar: ChannelOption?
    /// False when macOS hid network names, so own access points were guessed.
    public let namesAvailable: Bool
    /// Networks set aside as the Mac's own. With names hidden this is a guess:
    /// everything on exactly the same channel and width.
    public let ownOrSameChannel: Int
}

public enum ChannelAdvisor {
    static func milliwatts(_ dBm: Int) -> Double { pow(10, Double(dBm) / 10) }

    static func crowding(on channel: Channel, from neighbours: [Neighbour]) -> Crowding {
        let hits = neighbours.filter { ChannelMath.overlaps(channel, $0.channel) }
        guard !hits.isEmpty else { return .clear }
        return Crowding(count: hits.count,
                        loudestRSSI: hits.map(\.rssi).max(),
                        score: hits.reduce(0) { $0 + milliwatts($1.rssi) })
    }

    /// Splits a scan into other people's networks and the Mac's own router and mesh.
    /// With names: everything with the same name is ours.
    /// Without names: mesh units broadcast on exactly the same channel and width, so
    /// those are set aside as "possibly yours" (a neighbour on that exact channel is
    /// set aside too; the app asks for names to remove the doubt).
    static func split(_ scan: [Neighbour], current: Reading?) -> (others: [Neighbour], possiblyOwn: Int) {
        guard let current else { return (scan, 0) }
        if let name = current.networkName, !name.isEmpty {
            let others = scan.filter { $0.networkName != name }
            return (others, scan.count - others.count)
        }
        guard let channel = current.channel else { return (scan, 0) }
        let others = scan.filter { $0.channel != channel }
        return (others, scan.count - others.count)
    }

    public static func report(current: Reading?, scan: [Neighbour]) -> ChannelReport {
        let (others, possiblyOwn) = split(scan, current: current)
        let neighbours = others.sorted { $0.rssi > $1.rssi }
        let namesAvailable = scan.contains { $0.networkName != nil }
        let channel = current?.channel
        let currentCrowding = channel.map { crowding(on: $0, from: neighbours) }

        let candidates = channel.map { ChannelMath.candidates(band: $0.band, widthMHz: $0.widthMHz) } ?? []
        let options = candidates
            .map { ChannelOption(channel: $0, crowding: crowding(on: $0, from: neighbours)) }
            .sorted { a, b in
                if a.crowding.score != b.crowding.score { return a.crowding.score < b.crowding.score }
                if a.radarShared != b.radarShared { return !a.radarShared }
                return a.channel.number < b.channel.number
            }

        // Only suggest a move when neighbours matter (the loudest is within 20 dB of
        // our own signal) and the move is clearly better: at least 6 dB (4x) less
        // neighbour power, outside the block the Mac is already in.
        let neighboursMatter = currentCrowding?.loudestRSSI.map { loudest in
            (current?.rssi ?? -100) - loudest < 20
        } ?? false
        var suggestion: ChannelOption?
        if neighboursMatter, let channel, let now = currentCrowding, now.count > 0, let best = options.first,
           best.crowding.score * 4 <= now.score,
           !ChannelMath.memberChannels(of: best.channel).contains(channel.number) {
            suggestion = best
        }
        var withoutRadar: ChannelOption?
        if let s = suggestion, s.radarShared, let channel, let now = currentCrowding {
            withoutRadar = options.first {
                !$0.radarShared && $0.crowding.score * 4 <= now.score
                    && !ChannelMath.memberChannels(of: $0.channel).contains(channel.number)
            }
        }

        return ChannelReport(current: channel, currentCrowding: currentCrowding,
                             neighbours: neighbours, options: options,
                             suggestion: suggestion, suggestionWithoutRadar: withoutRadar,
                             namesAvailable: namesAvailable, ownOrSameChannel: possiblyOwn)
    }
}
