import SwiftUI
import WiFiDoctorCore

// Information architecture: the Overview answers the two questions people open the
// app with ("Is my Wi-Fi OK?" and "What do I do?"). Everything else is detail,
// one click away in the sidebar.

enum Page: String, CaseIterable, Identifiable {
    case overview, connection, networks, speed
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .connection: return "Connection"
        case .networks: return "Nearby Networks"
        case .speed: return "Speed"
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "stethoscope"
        case .connection: return "antenna.radiowaves.left.and.right"
        case .networks: return "chart.bar.xaxis"
        case .speed: return "speedometer"
        }
    }
}

struct MainWindow: View {
    @ObservedObject var model: AppModel
    @ObservedObject var location: LocationPermission
    @State private var page: Page?
    @State private var fix: Finding?

    init(model: AppModel, location: LocationPermission, initialPage: Page) {
        self.model = model
        self.location = location
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { p in
                Label(p.title, systemImage: p.symbol).tag(p)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            Group {
                if model.reading == nil {
                    ContentUnavailableView("Not Connected", systemImage: "wifi.slash",
                                           description: Text("Turn on Wi‑Fi and join a network to check it."))
                } else {
                    switch page ?? .overview {
                    case .overview: OverviewPage(model: model, page: $page, fix: $fix)
                    case .connection: ConnectionPage(model: model)
                    case .networks: NetworksPage(model: model, location: location)
                    case .speed: SpeedPage(model: model)
                    }
                }
            }
            .navigationTitle((page ?? .overview).title)
            .toolbar {
                ToolbarItem {
                    Button { model.scan() } label: {
                        Label("Check Again", systemImage: "arrow.clockwise")
                    }
                    .help("Measure again and rescan nearby networks")
                    .disabled(model.scanning)
                }
            }
        }
        .frame(minWidth: 760, minHeight: 540)
        .onAppear { model.windowOpened(); openPendingFix() }
        .onDisappear { model.windowClosed() }
        .onChange(of: model.pendingFix) { _, _ in openPendingFix() }
        .onChange(of: location.granted) { _, granted in if granted { model.scan() } }
        .sheet(item: $fix) { finding in
            FixSheet(model: model, finding: finding)
        }
    }

    private func openPendingFix() {
        guard let kind = model.pendingFix else { return }
        model.pendingFix = nil
        page = .overview
        fix = model.diagnosis?.findings.first { $0.kind == kind }
    }
}

// MARK: - Overview

struct OverviewPage: View {
    @ObservedObject var model: AppModel
    @Binding var page: Page?
    @Binding var fix: Finding?

    var body: some View {
        if let diagnosis = model.diagnosis, let reading = model.reading {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    verdict(diagnosis)
                    let others = diagnosis.findings.filter { $0.kind != .healthy && $0 != diagnosis.primary }
                    if !others.isEmpty {
                        alsoWorthFixing(others)
                    }
                    atAGlance(reading: reading, diagnosis: diagnosis)
                }
                .padding(32)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func verdict(_ diagnosis: Diagnosis) -> some View {
        let lead = diagnosis.primary ?? diagnosis.findings[0]
        return HStack(alignment: .top, spacing: 18) {
            Image(systemName: diagnosis.overall.symbol)
                .font(.system(size: 46))
                .foregroundStyle(diagnosis.overall.color)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(diagnosis.overall.headline)
                    .font(.largeTitle.weight(.semibold))
                Text(lead.title)
                    .font(.title3)
                Text(lead.summary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    if let primary = diagnosis.primary {
                        Button("Fix This…") { fix = primary }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                    }
                    Button(model.testing ? "Testing Speed…" : "Run Speed Test") {
                        model.runSpeedTest()
                        page = .speed
                    }
                    .disabled(model.testing)
                }
                .controlSize(.large)
                .padding(.top, 6)
            }
        }
    }

    private func alsoWorthFixing(_ findings: [Finding]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Also Worth Fixing").font(.headline)
            VStack(spacing: 0) {
                ForEach(findings) { finding in
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: finding.level.symbol)
                            .foregroundStyle(finding.level.color)
                            .symbolRenderingMode(.hierarchical)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(finding.title)
                            Text(finding.summary)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        Button("Fix…") { fix = finding }
                    }
                    .padding(12)
                    if finding != findings.last { Divider().padding(.leading, 40) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
        }
    }

    private func atAGlance(reading: Reading, diagnosis: Diagnosis) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("At a Glance").font(.headline)
            HStack(spacing: 12) {
                let signal = max(Diagnoser.signalLevel(reading.rssi).0, Diagnoser.snrLevel(reading.snr).0)
                GlanceTile(title: "Signal", value: signal == .good ? diagnosis.signalLabel : signal.word,
                           detail: "\(reading.rssi) dBm, \(reading.snr) dB above noise",
                           level: signal) {
                    page = .connection
                }
                GlanceTile(title: "Channel", value: channelValue,
                           detail: reading.channel.map { "Channel \($0.number), \($0.band.rawValue)" } ?? "Unknown",
                           level: channelLevel) {
                    page = .networks
                }
                GlanceTile(title: "Speed", value: model.history.first.map { "\(Int($0.downMbps.rounded())) Mbps" } ?? "Not tested",
                           detail: model.history.first.map { "Tested \($0.date.formatted(.relative(presentation: .named)))" }
                               ?? "Run a test to measure",
                           level: nil) {
                    page = .speed
                }
            }
        }
    }

    private var channelValue: String {
        guard model.lastScan != nil, let crowding = model.channels?.currentCrowding else {
            return model.scanning ? "Scanning…" : "Not scanned"
        }
        return crowding.count == 0 ? "Clear" : "Shared with \(crowding.count)"
    }

    private var channelLevel: Level? {
        guard model.lastScan != nil else { return nil }
        if model.channels?.suggestion != nil { return .fair }
        return .good
    }
}

struct GlanceTile: View {
    let title: String
    let value: String
    let detail: String
    let level: Level?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(title).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    if let level {
                        Image(systemName: level.symbol)
                            .foregroundStyle(level.color)
                            .symbolRenderingMode(.hierarchical)
                    }
                }
                Text(value).font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    Text("Details")
                    Image(systemName: "chevron.right")
                }
                .font(.caption)
                .foregroundStyle(.tint)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows \(title.lowercased()) details")
    }
}
