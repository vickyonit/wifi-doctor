import AppKit
import Foundation
import WiFiDoctorCore

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var reading: Reading?
    @Published private(set) var diagnosis: Diagnosis?
    @Published private(set) var channels: ChannelReport?
    @Published private(set) var routerAddress: String?
    @Published private(set) var scanning = false
    @Published private(set) var lastScan: Date?
    @Published private(set) var scanError: String?
    @Published private(set) var testing = false
    @Published private(set) var testError: String?
    @Published private(set) var history: [SpeedResult]
    /// Which screen the popup shows. Kept here, not in the view, so a fix in
    /// progress survives the popup closing while you change router settings.
    @Published var route: Route?
    @Published private(set) var fixBefore: Reading?
    @Published private(set) var fixResult: FixCheck?
    @Published private(set) var checking = false

    private let store: HistoryStore
    private let simulation: Simulation?
    private var timer: Timer?
    private var idleTimer: Timer?
    private var lastScanResults: [Neighbour] = []

    init(simulation: Simulation? = nil) {
        self.simulation = simulation
        store = HistoryStore(url: simulation == nil ? HistoryStore.defaultURL
                             : FileManager.default.temporaryDirectory.appendingPathComponent("wifi-doctor-demo.json"))
        history = simulation?.history ?? store.load()
        refresh()
        // Keeps the menu bar icon current while the window is closed. A reading is
        // cheap; scans only happen while the window is open or on request.
        idleTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    /// Live readings every few seconds while the popup is open.
    func windowOpened() {
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        if lastScan.map({ Date().timeIntervalSince($0) > 60 }) ?? true { scan() }
    }

    func windowClosed() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        reading = simulation?.reading ?? WiFiService.currentReading()
        diagnosis = reading.map(Diagnoser.diagnose)
        channels = ChannelAdvisor.report(current: reading, scan: lastScanResults)
        routerAddress = simulation == nil ? WiFiService.routerAddress() : "192.168.1.1"
    }

    func scan() {
        Task { await scanNow() }
    }

    func scanNow() async {
        guard !scanning else { return }
        if let simulation {
            lastScanResults = simulation.scan
            lastScan = Date()
            refresh()
            return
        }
        scanning = true
        scanError = nil
        let result = await Task.detached(priority: .userInitiated) { Result { try WiFiService.scan() } }.value
        scanning = false
        switch result {
        case .success(let networks):
            lastScanResults = networks
            lastScan = Date()
        case .failure(let error):
            scanError = "Couldn't scan: \(error.localizedDescription)"
        }
        refresh()
    }

    /// Measures again after a fix: a fresh reading and a fresh scan.
    func remeasure() async -> Reading? {
        try? await Task.sleep(for: .seconds(1))
        await scanNow()
        return reading
    }

    func runSpeedTest() {
        guard !testing, simulation == nil else { return }
        testing = true
        testError = nil
        let conditions = WiFiService.currentReading()
        Task {
            do {
                var result = try await SpeedTestRunner.run()
                result.conditions = conditions
                history = try store.append(result)
            } catch {
                testError = "The speed test didn't finish. Check you're online and try again."
            }
            testing = false
        }
    }

    func startFix(_ kind: FindingKind) {
        fixBefore = reading
        fixResult = nil
        route = .fix(kind)
    }

    func checkAgain(_ kind: FindingKind) async {
        guard let before = fixBefore, !checking else { return }
        checking = true
        if let after = await remeasure() {
            fixResult = FixGuide.check(kind, before: before, after: after)
        }
        checking = false
    }

    func finding(_ kind: FindingKind) -> Finding? {
        diagnosis?.findings.first { $0.kind == kind }
    }

    func fixPlan(for finding: Finding) -> FixPlan? {
        guard let reading else { return nil }
        return FixGuide.plan(for: finding, reading: reading, channels: channels, routerAddress: routerAddress)
    }

    func open(_ destination: FixDestination) {
        let url: URL?
        switch destination {
        case .routerSettings:
            url = routerAddress.flatMap { URL(string: "http://\($0)") }
        case .macWiFiSettings:
            url = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension")
        }
        guard let url else { return }
        let opened = NSWorkspace.shared.open(url)
        if CommandLine.arguments.contains("--log") { print("opened \(url.absoluteString) -> \(opened)"); fflush(stdout) }
    }
}

enum Route: Equatable {
    case fix(FindingKind)
    case connection, networks, speed
}

/// Example data for screenshots and demos (`--simulate slow`): the real slow
/// connection from the blog post, before any fix.
struct Simulation {
    let reading: Reading
    let scan: [Neighbour]
    let history: [SpeedResult]

    static let slow: Simulation = {
        func ch(_ n: Int, _ w: Int) -> Channel { Channel(number: n, band: n <= 14 ? .ghz2_4 : .ghz5, widthMHz: w) }
        func nb(_ n: Int, _ w: Int, _ rssi: Int) -> Neighbour { Neighbour(networkName: nil, channel: ch(n, w), rssi: rssi) }
        let reading = Reading(networkName: "Home", channel: ch(157, 80), rssi: -75, noise: -85,
                              txRateMbps: 40, phyMode: "802.11ac", security: .wpaMixed)
        let scan = [nb(36, 80, -73), nb(36, 160, -73), nb(36, 80, -73), nb(48, 80, -74),
                    nb(149, 80, -68), nb(13, 40, -59), nb(6, 20, -63), nb(1, 40, -70)]
        let test = SpeedResult(date: Date().addingTimeInterval(-600), downMbps: 19.6, upMbps: 25.7,
                               idleLatencyMs: 97, busyLatencyDownMs: 734, busyLatencyUpMs: 2868,
                               conditions: reading)
        return Simulation(reading: reading, scan: scan, history: [test])
    }()

    /// One example per problem, for the how-to guides' screenshots.
    static func named(_ name: String) -> Simulation? {
        func ch(_ n: Int, _ w: Int) -> Channel { Channel(number: n, band: n <= 14 ? .ghz2_4 : .ghz5, widthMHz: w) }
        func nb(_ n: Int, _ w: Int, _ rssi: Int) -> Neighbour { Neighbour(networkName: nil, channel: ch(n, w), rssi: rssi) }
        func make(_ c: Channel, _ rssi: Int, _ noise: Int, _ tx: Double, _ phy: String, _ sec: SecurityKind,
                  _ scan: [Neighbour], down: Double, up: Double) -> Simulation {
            let r = Reading(networkName: "Home", channel: c, rssi: rssi, noise: noise, txRateMbps: tx, phyMode: phy, security: sec)
            let t = SpeedResult(date: Date().addingTimeInterval(-600), downMbps: down, upMbps: up, idleLatencyMs: 30,
                                busyLatencyDownMs: 180, busyLatencyUpMs: 240, conditions: r)
            return Simulation(reading: r, scan: scan, history: [t])
        }
        let around = [nb(36, 80, -82), nb(52, 80, -86), nb(6, 20, -70), nb(11, 20, -74)]
        switch name {
        case "slow": return .slow
        case "crowded": return make(ch(157, 80), -62, -80, 200, "802.11ac", .wpa2,
                                    around + [nb(149, 80, -55), nb(157, 40, -66)], down: 45, up: 38)
        case "weak": return make(ch(36, 80), -77, -94, 117, "802.11ac", .wpa2, around, down: 38, up: 30)
        case "security": return make(ch(36, 80), -50, -93, 54, "802.11ac", .wpaMixed, around, down: 31, up: 29)
        case "capped": return make(ch(36, 80), -52, -93, 54, "802.11ac", .wpa2, around, down: 33, up: 30)
        case "band": return make(ch(6, 20), -50, -92, 144, "802.11n", .wpa2, around, down: 62, up: 40)
        case "good": return make(ch(36, 80), -44, -92, 866, "802.11ac", .wpa2, around, down: 190, up: 127)
        default: return nil
        }
    }
}
