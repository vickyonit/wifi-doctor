import Charts
import SwiftUI
import WiFiDoctorCore

// MARK: - Connection

struct ConnectionPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let r = model.reading, let d = model.diagnosis {
            Form {
                Section {
                    LabeledContent("Signal") {
                        HStack(spacing: 8) {
                            SignalBars(rssi: r.rssi)
                            Text("\(d.signalLabel), \(r.rssi) dBm").monospacedDigit()
                        }
                    }
                    LabeledContent("Background Noise", value: "\(r.noise) dBm")
                    LabeledContent("Signal Above Noise", value: "\(d.snrLabel), \(r.snr) dB")
                } header: {
                    Text("Signal")
                } footer: {
                    Text("Signal above noise matters most: 25 dB or more is comfortable, under 15 dB is slow and unreliable. Strong is about −60 dBm or higher.")
                }
                Section("Link") {
                    LabeledContent("Link Rate", value: "\(Int(r.txRateMbps)) Mbps")
                    LabeledContent("Wi‑Fi Standard", value: r.phyMode)
                    if let c = r.channel {
                        LabeledContent("Band", value: c.band.rawValue)
                        LabeledContent("Channel", value: "\(c.number), \(c.widthMHz) MHz wide")
                    }
                    LabeledContent("Security", value: r.security.rawValue)
                }
                Section("Network") {
                    LabeledContent("Name", value: r.networkName ?? "Hidden by macOS")
                    LabeledContent("Router Address", value: model.routerAddress ?? "Unknown")
                }
            }
            .formStyle(.grouped)
        }
    }
}

// MARK: - Nearby networks

struct NetworksPage: View {
    @ObservedObject var model: AppModel
    @ObservedObject var location: LocationPermission

    var body: some View {
        Form {
            if let report = model.channels, let reading = model.reading, model.lastScan != nil {
                Section {
                    let crowding = report.currentCrowding ?? .clear
                    LabeledContent("Your Channel", value: reading.channel.map { "\($0.number), \($0.widthMHz) MHz" } ?? "Unknown")
                    LabeledContent("Sharing It", value: crowding.count == 0 ? "No other networks" : crowding.label)
                    LabeledContent("Best Channel Nearby") {
                        if let s = report.suggestion {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(s.rangeLabel)
                                if s.radarShared {
                                    Text("Shared with radar").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } else {
                            Text("Yours is as good as any")
                        }
                    }
                } header: {
                    Text("Your Channel")
                } footer: {
                    if let s = report.suggestion, s.radarShared, let alt = report.suggestionWithoutRadar {
                        Text("Some devices and mesh units can't use radar-shared channels. The best alternative is \(alt.rangeLabel).")
                    }
                }

                if !report.neighbours.isEmpty {
                    Section("Loudest Network per Channel") {
                        ChannelChart(report: report, reading: reading)
                    }
                }

                Section {
                    ForEach(Array(report.neighbours.enumerated()), id: \.offset) { _, n in
                        LabeledContent {
                            HStack(spacing: 8) {
                                SignalBars(rssi: n.rssi)
                                Text("\(n.rssi) dBm").monospacedDigit().frame(width: 64, alignment: .trailing)
                            }
                        } label: {
                            Text(n.networkName ?? "Name hidden")
                            Text("Channel \(n.channel.number) · \(n.channel.band.rawValue) · \(n.channel.widthMHz) MHz")
                        }
                    }
                } header: {
                    Text("Other Networks (\(report.neighbours.count))")
                } footer: {
                    if !report.namesAvailable {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("macOS hides network names unless an app has location permission, so networks on exactly your channel are treated as your own router and mesh units. WiFi Doctor never reads your location.")
                            if location.undecided {
                                Button("Show Network Names…") { location.request() }
                            }
                        }
                    }
                }
            } else if model.scanning {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Scanning nearby networks…").foregroundStyle(.secondary)
                }
            } else if let error = model.scanError {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Speed

struct SpeedPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section {
                if let latest = model.history.first {
                    let previous = model.history.dropFirst().first
                    HStack(spacing: 0) {
                        SpeedFigure(symbol: "arrow.down.circle.fill", label: "Download",
                                    value: latest.downMbps, before: previous?.downMbps)
                        Divider().frame(height: 52)
                        SpeedFigure(symbol: "arrow.up.circle.fill", label: "Upload",
                                    value: latest.upMbps, before: previous?.upMbps)
                    }
                    .padding(.vertical, 6)
                    LabeledContent("Delay When Idle", value: "\(Int(latest.idleLatencyMs)) ms")
                    if let busy = latest.busyLatencyDownMs {
                        LabeledContent("Delay When Busy", value: "\(Int(busy)) ms")
                    }
                }
                HStack {
                    if model.testing {
                        ProgressView().controlSize(.small)
                        Text("Testing… about 30 seconds").foregroundStyle(.secondary)
                    } else if let latest = model.history.first {
                        Text("Tested \(latest.date.formatted(.relative(presentation: .named)))")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Test before and after each change to see whether it helped.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Run Speed Test") { model.runSpeedTest() }
                        .disabled(model.testing)
                }
                if let error = model.testError {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            } header: {
                Text("Latest Test")
            } footer: {
                Text("Delay when busy is how long a request waits while the line is in use. High values are what make calls freeze. The test is built into macOS and connects to Apple's servers.")
            }

            if model.history.count >= 2 {
                Section("Download Over Time") {
                    HistoryChart(history: Array(model.history.prefix(12).reversed()))
                }
                Section("History") {
                    ForEach(model.history.prefix(20)) { r in
                        LabeledContent {
                            Text("↓ \(Int(r.downMbps.rounded()))  ↑ \(Int(r.upMbps.rounded())) Mbps").monospacedDigit()
                        } label: {
                            Text(r.date.formatted(date: .abbreviated, time: .shortened))
                            if let c = r.conditions {
                                Text("\(c.rssi) dBm\(c.channel.map { " · channel \($0.number)" } ?? "")")
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Components

struct SignalBars: View {
    let rssi: Int

    private var filled: Int {
        switch rssi {
        case (-60)...: return 4
        case (-67)...: return 3
        case (-75)...: return 2
        default: return 1
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<4) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i < filled ? Diagnoser.signalLevel(rssi).0.color : Color.secondary.opacity(0.25))
                    .frame(width: 4, height: CGFloat(5 + i * 3))
            }
        }
        .accessibilityLabel("Signal strength \(filled) of 4")
    }
}

/// Loudest network on each channel in your band, with your own channel highlighted.
struct ChannelChart: View {
    let report: ChannelReport
    let reading: Reading

    private struct Bar: Identifiable {
        let channel: Int
        let rssi: Int
        let yours: Bool
        var id: Int { channel }
    }

    private var bars: [Bar] {
        guard let current = reading.channel else { return [] }
        var loudest: [Int: Int] = [:]
        for n in report.neighbours where n.channel.band == current.band {
            loudest[n.channel.number] = max(loudest[n.channel.number] ?? -100, n.rssi)
        }
        loudest[current.number] = max(loudest[current.number] ?? -100, reading.rssi)
        return loudest.keys.sorted().map { Bar(channel: $0, rssi: loudest[$0]!, yours: $0 == current.number) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Chart(bars) { bar in
                BarMark(x: .value("Channel", String(bar.channel)), y: .value("Strength", bar.rssi + 100))
                    .foregroundStyle(bar.yours ? Color.blue : Color.secondary.opacity(0.4))
                    .cornerRadius(3)
                    .annotation(position: .top) {
                        Text("\(bar.rssi)").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .chartYAxis(.hidden)
            .chartYScale(domain: 0...90)
            .frame(height: 130)
            .accessibilityLabel("Loudest network per channel, in dBm")
            HStack(spacing: 14) {
                legend(.blue, "Your channel (your signal)")
                legend(Color.secondary.opacity(0.4), "Other networks")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            Text(text)
        }
    }
}

struct SpeedFigure: View {
    let symbol: String
    let label: String
    let value: Double
    let before: Double?

    var body: some View {
        VStack(spacing: 2) {
            Label(label, systemImage: symbol).font(.caption).foregroundStyle(.secondary)
            Text("\(Int(value.rounded()))").font(.system(.largeTitle, design: .rounded).weight(.semibold)).monospacedDigit()
                + Text(" Mbps").font(.callout).foregroundColor(.secondary)
            if let before, before > 0 {
                let change = Int(((value - before) / before * 100).rounded())
                Text("\(change >= 0 ? "+" : "")\(change)% since last test").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct HistoryChart: View {
    let history: [SpeedResult]

    var body: some View {
        Chart(Array(history.enumerated()), id: \.offset) { i, r in
            LineMark(x: .value("Test", i), y: .value("Download", r.downMbps)).interpolationMethod(.monotone)
            PointMark(x: .value("Test", i), y: .value("Download", r.downMbps)).symbolSize(20)
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel { if let v = value.as(Double.self) { Text("\(Int(v)) Mbps") } }
            }
        }
        .frame(height: 110)
        .accessibilityLabel("Download speed over the last \(history.count) tests")
    }
}

extension Level {
    var color: Color {
        switch self {
        case .good: return .green
        case .fair: return .orange
        case .poor: return .red
        }
    }

    var symbol: String {
        switch self {
        case .good: return "checkmark.circle.fill"
        case .fair: return "exclamationmark.triangle.fill"
        case .poor: return "exclamationmark.octagon.fill"
        }
    }

    var word: String {
        switch self {
        case .good: return "Good"
        case .fair: return "Fair"
        case .poor: return "Poor"
        }
    }

    var headline: String {
        switch self {
        case .good: return "Wi‑Fi Looks Good"
        case .fair: return "Wi‑Fi Could Be Faster"
        case .poor: return "Wi‑Fi Needs Attention"
        }
    }
}

enum AppInfo {
    static let repoURL = URL(string: "https://github.com/vickyonit/wifi-doctor")!

    @MainActor
    static func showAbout() {
        let credits = NSMutableAttributedString(
            string: "Explains why your Wi‑Fi is slow and how to fix it.\nReadings stay on this Mac.\n\n",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        credits.append(NSAttributedString(string: "github.com/vickyonit/wifi-doctor",
                                          attributes: [.link: repoURL, .font: NSFont.systemFont(ofSize: 11)]))
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}
