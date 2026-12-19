import QuotaMonitorCore
import SwiftUI

struct SettingsInlineView: View {
    @Bindable var store: QuotaStore
    let onDone: () -> Void

    private let intervals: [(label: String, seconds: Int)] = [
        ("1 min", 60),
        ("3 min", 180),
        ("5 min", 300),
        ("10 min", 600)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Preferences")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button("Done") {
                    onDone()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Menu bar icon")
                            .font(.system(size: 11.5, weight: .medium))
                        Spacer()
                        Picker("", selection: $store.menuBarDisplayStyle) {
                            ForEach(MenuBarDisplayStyle.allCases) { style in
                                Text(style.rawValue).tag(style)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 210)
                    }
                    Text(store.menuBarDisplayStyle.descriptionText)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Text("Auto-refresh")
                        .font(.system(size: 11.5))
                    Spacer()
                    Picker("", selection: $store.refreshIntervalSeconds) {
                        ForEach(intervals, id: \.seconds) { item in
                            Text(item.label).tag(item.seconds)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }

                HStack {
                    Text("Low-quota alert")
                        .font(.system(size: 11.5))
                    Spacer()
                    Picker("", selection: $store.criticalThresholdPercent) {
                        Text("10%").tag(10)
                        Text("15%").tag(15)
                        Text("20%").tag(20)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                }

                Toggle(isOn: $store.showInactiveAgents) {
                    Text("Show inactive agents in popover")
                        .font(.system(size: 11.5))
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                Divider()

                VStack(alignment: .leading, spacing: 5) {
                    Text("Alert Icon Preview Mode")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $store.simulationMode) {
                        ForEach(PreviewAlertSimulation.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    Text("Preview how the menu bar icon switches to a red alert badge when a 5h or Weekly quota drops to ≤\(store.criticalThresholdPercent)%.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }
}
