import SwiftUI
import WiFiDoctorCore

// The whole app lives in this popup. Information architecture:
//   Home answers "Is my Wi-Fi OK?" and "What do I do?" in the first two lines,
//   with one primary action. Fixes and details slide in on demand, one level deep,
//   with a back button. Nothing else competes for attention.

struct PopoverView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var location: LocationPermission

    var body: some View {
        Group {
            switch model.route {
            case nil:
                HomeView(model: model, location: location)
            case .fix(let kind):
                FixView(model: model, kind: kind)
            case .connection:
                DetailScreen(title: "Connection", model: model) { ConnectionPage(model: model) }
            case .networks:
                DetailScreen(title: "Nearby Networks", model: model) { NetworksPage(model: model, location: location) }
            case .speed:
                DetailScreen(title: "Speed", model: model, height: model.history.count > 1 ? 500 : 340) { SpeedPage(model: model) }
            }
        }
        .frame(width: 380)
        // Thick material keeps the native translucency while stopping text behind
        // the popup from showing through.
        .background(.thickMaterial)
        .animation(.easeInOut(duration: 0.18), value: model.route)
        .onAppear {
            // Menu bar apps aren't active by default; without this the popup draws
            // as an inactive window and its main button loses its colour.
            NSApp.activate(ignoringOtherApps: true)
            model.windowOpened()
        }
        .onDisappear { model.windowClosed() }
        .onChange(of: location.granted) { _, granted in if granted { model.scan() } }
    }
}

// MARK: - Home

struct HomeView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var location: LocationPermission

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let diagnosis = model.diagnosis, let reading = model.reading {
                VStack(alignment: .leading, spacing: 16) {
                    lead(diagnosis)
                    let others = diagnosis.findings.filter { $0.kind != .healthy && $0 != diagnosis.primary }
                    if !others.isEmpty {
                        RowGroup(title: "Also Worth Fixing") {
                            ForEach(others) { f in
                                NavRow(symbol: f.level.symbol, tint: f.level.color, title: f.title) {
                                    model.startFix(f.kind)
                                }
                            }
                        }
                    }
                    RowGroup(title: "Details") {
                        NavRow(symbol: "antenna.radiowaves.left.and.right", title: "Signal",
                               value: "\(signalWord(diagnosis, reading)), \(reading.rssi) dBm") {
                            model.route = .connection
                        }
                        NavRow(symbol: "chart.bar.xaxis", title: "Channel", value: channelValue(reading)) {
                            model.route = .networks
                        }
                        NavRow(symbol: "speedometer", title: "Speed", value: speedValue) {
                            model.route = .speed
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            } else {
                ContentUnavailableView("Not Connected", systemImage: "wifi.slash",
                                       description: Text("Turn on Wi‑Fi and join a network to check it."))
                    .frame(height: 200)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: model.diagnosis?.overall.symbol ?? "wifi.slash")
                .font(.system(size: 30))
                .foregroundStyle(model.diagnosis?.overall.color ?? .secondary)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.diagnosis?.overall.headline ?? "Not Connected")
                    .font(.headline)
                Text(model.diagnosis.map { ($0.primary ?? $0.findings[0]).title } ?? "Join a Wi‑Fi network")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            MoreMenu(model: model, location: location)
        }
        .padding(16)
    }

    @ViewBuilder
    private func lead(_ diagnosis: Diagnosis) -> some View {
        if let primary = diagnosis.primary {
            VStack(alignment: .leading, spacing: 12) {
                Text(primary.summary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { model.startFix(primary.kind) } label: {
                    Text("Fix This").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        } else {
            Text(diagnosis.findings[0].summary)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func signalWord(_ d: Diagnosis, _ r: Reading) -> String {
        let level = max(Diagnoser.signalLevel(r.rssi).0, Diagnoser.snrLevel(r.snr).0)
        return level == .good ? d.signalLabel : level.word
    }

    private func channelValue(_ r: Reading) -> String {
        let number = r.channel.map { "\($0.number)" } ?? "?"
        guard model.lastScan != nil, let crowding = model.channels?.currentCrowding else {
            return model.scanning ? "Scanning…" : number
        }
        return crowding.count == 0 ? "Clear, \(number)" : "Shared, \(number)"
    }

    private var speedValue: String {
        if model.testing { return "Testing…" }
        return model.history.first.map { "\(Int($0.downMbps.rounded())) Mbps" } ?? "Not tested"
    }
}

struct MoreMenu: View {
    @ObservedObject var model: AppModel
    @ObservedObject var location: LocationPermission

    var body: some View {
        Menu {
            Button("Check Again") { model.scan() }
                .keyboardShortcut("r")
                .disabled(model.scanning)
            Button(model.testing ? "Speed Test Running…" : "Run Speed Test") { model.runSpeedTest() }
                .keyboardShortcut("t")
                .disabled(model.testing)
            if location.undecided {
                Divider()
                Button("Show Network Names…") { location.request() }
            }
            Divider()
            Button("About WiFi Doctor") { AppInfo.showAbout() }
            Button("Quit WiFi Doctor") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis.circle").font(.title3)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("More")
    }
}

// MARK: - Navigation pieces

/// A titled group of tappable rows, like a grouped list in System Settings.
struct RowGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            VStack(spacing: 0) {
                content
            }
            .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.45)))
        }
    }
}

struct NavRow: View {
    let symbol: String
    var tint: Color = .secondary
    let title: String
    var value: String? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: 20)
                Text(title).lineLimit(1)
                Spacer(minLength: 8)
                if let value {
                    Text(value).foregroundStyle(.secondary).lineLimit(1).monospacedDigit()
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? Color.primary.opacity(0.06) : .clear))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Header with a back button, for every screen below Home.
struct BackHeader: View {
    let title: String
    let back: () -> Void

    var body: some View {
        ZStack {
            Text(title).font(.headline).lineLimit(1).padding(.horizontal, 90)
            HStack {
                Button(action: back) {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left").fontWeight(.semibold)
                        Text("Overview")
                    }
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
    }
}

struct DetailScreen<Content: View>: View {
    let title: String
    @ObservedObject var model: AppModel
    /// Forms scroll themselves and don't report a natural height, so each
    /// screen says how tall it needs to be.
    var height: CGFloat = 500
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            BackHeader(title: title) { model.route = nil }
            Divider()
            content.frame(height: height)
        }
    }
}

// MARK: - Fix

struct FixView: View {
    @ObservedObject var model: AppModel
    let kind: FindingKind
    /// As tall as the steps need, scrolling only past 560 pt.
    @State private var contentHeight: CGFloat = 400

    private func details(_ plan: FixPlan) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if let result = model.fixResult { ResultCard(check: result) }
            Text(plan.why)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            StepList(steps: plan.steps)
            if let caution = plan.caution {
                Label(caution, systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let finding = model.finding(kind) ?? model.fixBefore.flatMap({ Diagnoser.diagnose($0).findings.first { $0.kind == kind } }),
               let plan = model.fixPlan(for: finding) {
                BackHeader(title: plan.title) { model.route = nil }
                Divider()
                // As tall as the steps need, scrolling only past 560 pt.
                ScrollView {
                    details(plan)
                        .background(GeometryReader { g in
                            Color.clear.preference(key: HeightKey.self, value: g.size.height)
                        })
                }
                .frame(height: min(contentHeight, 560))
                .onPreferenceChange(HeightKey.self) { contentHeight = $0 }
                Divider()
                HStack {
                    switch plan.destination {
                    case .routerSettings:
                        Button("Open Router Settings") { model.open(.routerSettings) }
                            .disabled(model.routerAddress == nil)
                            .help(model.routerAddress.map { "Opens http://\($0) in your browser" } ?? "Router address not found")
                    case .macWiFiSettings:
                        Button("Open Wi‑Fi Settings") { model.open(.macWiFiSettings) }
                    case nil:
                        EmptyView()
                    }
                    Spacer()
                    Button(model.checking ? "Checking…" : "Check Again") {
                        Task { await model.checkAgain(kind) }
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.checking || model.fixBefore == nil)
                }
                .padding(12)
            } else {
                BackHeader(title: "Fixed") { model.route = nil }
                Divider()
                if let result = model.fixResult { ResultCard(check: result).padding(16) }
                Text("This problem is no longer showing.").foregroundStyle(.secondary).padding(16)
            }
        }
    }
}

struct StepList: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(.quaternary))
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                    Text(step).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct ResultCard: View {
    let check: FixCheck

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(check.message, systemImage: check.resolved ? "checkmark.circle.fill" : "clock.arrow.circlepath")
                .font(.callout.weight(.semibold))
                .foregroundStyle(check.resolved ? Color.green : Color.orange)
                .symbolRenderingMode(.hierarchical)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                ForEach(check.comparisons, id: \.label) { line in
                    GridRow {
                        Text(line.label).foregroundStyle(.secondary)
                        Text(line.before).monospacedDigit()
                        Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                        Text(line.after).monospacedDigit().fontWeight(line.improved ? .semibold : .regular)
                    }
                }
            }
            .font(.callout)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.45)))
    }
}

private struct HeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
