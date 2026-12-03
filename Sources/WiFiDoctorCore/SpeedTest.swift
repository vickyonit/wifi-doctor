import Foundation

public struct SpeedResult: Codable, Sendable, Identifiable {
    public let date: Date
    public let downMbps: Double
    public let upMbps: Double
    public let idleLatencyMs: Double
    /// How long a request waits while the line is busy downloading. Lower is better.
    public let busyLatencyDownMs: Double?
    public let busyLatencyUpMs: Double?
    /// The Wi-Fi link at the time of the test, for before/after comparisons.
    public var conditions: Reading?

    public var id: Date { date }

    public init(date: Date, downMbps: Double, upMbps: Double, idleLatencyMs: Double,
                busyLatencyDownMs: Double?, busyLatencyUpMs: Double?, conditions: Reading?) {
        self.date = date
        self.downMbps = downMbps
        self.upMbps = upMbps
        self.idleLatencyMs = idleLatencyMs
        self.busyLatencyDownMs = busyLatencyDownMs
        self.busyLatencyUpMs = busyLatencyUpMs
        self.conditions = conditions
    }
}

public enum SpeedTestError: Error, Equatable {
    case unreadable
    case missingField(String)
}

/// Reads the JSON that `/usr/bin/networkQuality -c` prints.
public enum SpeedTestParser {
    public static func parse(_ data: Data, date: Date = Date()) throws -> SpeedResult {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SpeedTestError.unreadable
        }
        func number(_ key: String) -> Double? { (obj[key] as? NSNumber)?.doubleValue }
        guard let dl = number("dl_throughput") else { throw SpeedTestError.missingField("dl_throughput") }
        guard let ul = number("ul_throughput") else { throw SpeedTestError.missingField("ul_throughput") }
        guard let rtt = number("base_rtt") else { throw SpeedTestError.missingField("base_rtt") }
        // Responsiveness is round trips per minute under load; 60,000 / RPM gives milliseconds.
        func busy(_ key: String) -> Double? { number(key).flatMap { $0 > 0 ? 60_000 / $0 : nil } }
        return SpeedResult(date: date,
                           downMbps: dl / 1_000_000,
                           upMbps: ul / 1_000_000,
                           idleLatencyMs: rtt,
                           busyLatencyDownMs: busy("dl_responsiveness"),
                           busyLatencyUpMs: busy("ul_responsiveness"),
                           conditions: nil)
    }
}

/// Keeps the last few speed tests on disk so changes can be compared.
public struct HistoryStore: Sendable {
    public let url: URL
    public let limit: Int

    public init(url: URL, limit: Int = 50) {
        self.url = url
        self.limit = limit
    }

    public static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("WiFi Doctor/history.json")
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// Newest first. A missing or damaged file reads as empty history.
    public func load() -> [SpeedResult] {
        guard let data = try? Data(contentsOf: url),
              let list = try? Self.decoder.decode([SpeedResult].self, from: data) else { return [] }
        return list
    }

    @discardableResult
    public func append(_ result: SpeedResult) throws -> [SpeedResult] {
        let list = Array(([result] + load()).prefix(limit))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Self.encoder.encode(list).write(to: url, options: .atomic)
        return list
    }
}
