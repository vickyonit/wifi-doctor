import Foundation

public enum Band: String, Codable, Sendable {
    case ghz2_4 = "2.4 GHz"
    case ghz5 = "5 GHz"
    case ghz6 = "6 GHz"
    case unknown = "Unknown band"
}

/// How the network is protected, reduced to what matters for speed.
public enum SecurityKind: String, Codable, Sendable {
    case open = "Open"
    case wep = "WEP"
    case wpa = "WPA"
    case wpaMixed = "WPA/WPA2"
    case wpa2 = "WPA2"
    case wpa3 = "WPA3"
    case wpa2wpa3 = "WPA2/WPA3"
    case enterprise = "Enterprise"
    case other = "Other"

    /// Modes that usually mean the router still allows TKIP, which caps Wi-Fi at 54 Mbps.
    public var allowsLegacyCipher: Bool {
        self == .wpa || self == .wpaMixed || self == .wep
    }
}

public struct Channel: Codable, Hashable, Sendable {
    public let number: Int
    public let band: Band
    public let widthMHz: Int

    public init(number: Int, band: Band, widthMHz: Int) {
        self.number = number
        self.band = band
        self.widthMHz = widthMHz
    }

    public var label: String {
        "\(number) (\(band.rawValue), \(widthMHz) MHz)"
    }
}

/// One reading of the Mac's current Wi-Fi link.
public struct Reading: Codable, Sendable {
    public let networkName: String?
    public let channel: Channel?
    public let rssi: Int
    public let noise: Int
    public let txRateMbps: Double
    public let phyMode: String
    public let security: SecurityKind

    public init(networkName: String?, channel: Channel?, rssi: Int, noise: Int,
                txRateMbps: Double, phyMode: String, security: SecurityKind) {
        self.networkName = networkName
        self.channel = channel
        self.rssi = rssi
        self.noise = noise
        self.txRateMbps = txRateMbps
        self.phyMode = phyMode
        self.security = security
    }

    /// Signal above noise, in dB. Higher is better; 25 dB or more is comfortable.
    public var snr: Int { rssi - noise }
}

/// A network seen in a scan.
public struct Neighbour: Hashable, Sendable {
    public let networkName: String?
    public let channel: Channel
    public let rssi: Int

    public init(networkName: String?, channel: Channel, rssi: Int) {
        self.networkName = networkName
        self.channel = channel
        self.rssi = rssi
    }
}
