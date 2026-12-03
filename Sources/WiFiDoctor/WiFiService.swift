import CoreWLAN
import SystemConfiguration
import WiFiDoctorCore

/// Reads the Mac's Wi-Fi through CoreWLAN. Nothing here leaves the Mac.
enum WiFiService {
    static var interface: CWInterface? { CWWiFiClient.shared().interface() }

    /// The router's address on the local network, for "Open Router Settings".
    static func routerAddress() -> String? {
        let key = "State:/Network/Global/IPv4" as CFString
        let info = SCDynamicStoreCopyValue(nil, key) as? [String: Any]
        return info?["Router"] as? String
    }

    static func currentReading() -> Reading? {
        guard let iface = interface, iface.powerOn(), iface.rssiValue() != 0 else { return nil }
        return Reading(networkName: iface.ssid(),
                       channel: iface.wlanChannel().flatMap(channel),
                       rssi: iface.rssiValue(),
                       noise: iface.noiseMeasurement(),
                       txRateMbps: iface.transmitRate(),
                       phyMode: phy(iface.activePHYMode()),
                       security: security(iface.security()))
    }

    /// A full scan takes a few seconds; call it off the main thread.
    static func scan() throws -> [Neighbour] {
        guard let iface = interface else { return [] }
        return try iface.scanForNetworks(withSSID: nil).compactMap { net in
            guard let c = net.wlanChannel.flatMap(channel) else { return nil }
            return Neighbour(networkName: net.ssid, channel: c, rssi: net.rssiValue)
        }
    }

    static func channel(_ c: CWChannel) -> Channel? {
        let band: Band
        switch c.channelBand {
        case .band2GHz: band = .ghz2_4
        case .band5GHz: band = .ghz5
        case .band6GHz: band = .ghz6
        default: band = .unknown
        }
        let width: Int
        switch c.channelWidth {
        case .width20MHz: width = 20
        case .width40MHz: width = 40
        case .width80MHz: width = 80
        case .width160MHz: width = 160
        default: width = 20
        }
        return Channel(number: c.channelNumber, band: band, widthMHz: width)
    }

    static func phy(_ mode: CWPHYMode) -> String {
        switch mode {
        case .mode11a: return "802.11a"
        case .mode11b: return "802.11b"
        case .mode11g: return "802.11g"
        case .mode11n: return "802.11n"
        case .mode11ac: return "802.11ac"
        case .mode11ax: return "802.11ax"
        case .modeNone: return "None"
        default: return "802.11be"
        }
    }

    static func security(_ s: CWSecurity) -> SecurityKind {
        switch s {
        case .none: return .open
        case .WEP, .dynamicWEP: return .wep
        case .wpaPersonal: return .wpa
        case .wpaPersonalMixed: return .wpaMixed
        case .wpa2Personal, .personal: return .wpa2
        case .wpa3Personal: return .wpa3
        case .wpa3Transition: return .wpa2wpa3
        case .wpaEnterprise, .wpaEnterpriseMixed, .wpa2Enterprise, .enterprise, .wpa3Enterprise:
            return .enterprise
        default: return .other
        }
    }
}
