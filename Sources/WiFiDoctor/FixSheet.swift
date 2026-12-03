import SwiftUI
import WiFiDoctorCore

/// Step-by-step fix for one problem, with a way to confirm it worked.
struct FixSheet: View {
    @ObservedObject var model: AppModel
    let finding: Finding
    @Environment(\.dismiss) private var dismiss
    @State private var before: Reading?
    @State private var result: FixCheck?
    @State private var checking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let plan = model.fixPlan(for: finding) {
                VStack(alignment: .leading, spacing: 20) {
                        header(plan)
                        steps(plan)
                        if let caution = plan.caution {
                            Label(caution, systemImage: "info.circle")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let result { resultView(result) }
                }
                .padding(24)
                Divider()
                buttons(plan)
                    .padding(16)
            }
        }
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { before = model.reading }
    }

    private func header(_ plan: FixPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(plan.title).font(.title2.weight(.semibold))
            Text(plan.why).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func steps(_ plan: FixPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(plan.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(index + 1)")
                        .font(.callout.weight(.semibold).monospacedDigit())
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(.quaternary))
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                    Text(step).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func resultView(_ check: FixCheck) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(check.message, systemImage: check.resolved ? "checkmark.circle.fill" : "clock.arrow.circlepath")
                .foregroundStyle(check.resolved ? Color.green : Color.orange)
                .font(.headline)
                .symbolRenderingMode(.hierarchical)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                ForEach(check.comparisons, id: \.label) { line in
                    GridRow {
                        Text(line.label).foregroundStyle(.secondary)
                        Text(line.before).monospacedDigit()
                        Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                        Text(line.after).monospacedDigit()
                            .fontWeight(line.improved ? .semibold : .regular)
                    }
                }
            }
            .font(.callout)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
    }

    private func buttons(_ plan: FixPlan) -> some View {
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
            Button("Done") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(checking ? "Checking…" : "Check Again") {
                Task {
                    checking = true
                    if let after = await model.remeasure(), let before {
                        result = FixGuide.check(finding.kind, before: before, after: after)
                    }
                    checking = false
                }
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .disabled(checking || before == nil)
        }
    }
}
