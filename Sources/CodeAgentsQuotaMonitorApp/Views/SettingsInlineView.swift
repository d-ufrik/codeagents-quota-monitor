import AppKit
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
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Preferences")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button {
                    onDone()
                } label: {
                    Text("Done")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3.5)
                        .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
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

                VStack(alignment: .leading, spacing: 3) {
                    Toggle(isOn: $store.autoNotifyWhenReady) {
                        Text("Notify in menu bar when depleted quota resets")
                            .font(.system(size: 11.5))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    Text("Shows a green Ready capsule when a 0% or watched quota resets (clears on first click or after 15 min).")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Toggle(isOn: $store.notifyOnEarlyResets) {
                        Text("Notify on surprise early quota resets")
                            .font(.system(size: 11.5))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    Text("Detects when a provider grants an unscheduled full reset before expiration and highlights it in the menu bar.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }

                Toggle(isOn: $store.showInactiveAgents) {
                    Text("Show inactive agents in popover")
                        .font(.system(size: 11.5))
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                Divider()

                // Transparent GitHub Releases Auto-Updater
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Updates")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("v\(store.currentVersion.description)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }

                    Toggle(isOn: $store.automaticallyCheckForUpdates) {
                        Text("Check for updates automatically")
                            .font(.system(size: 11.5))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    HStack(spacing: 8) {
                        Button {
                            Task { await store.checkForUpdates(userInitiated: true) }
                        } label: {
                            HStack(spacing: 5) {
                                if case .checking = store.updateState {
                                    ProgressView()
                                        .controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                Text("Check for Updates Now")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(isUpdateBusy)

                        Spacer(minLength: 4)

                        updateStatusSummaryView
                    }
                }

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
                    Text("Preview how the menu bar icon transitions between live bars, ≤\(store.criticalThresholdPercent)% red alert, 0% depleted bars, and green Ready notifications.")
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

    private var isUpdateBusy: Bool {
        switch store.updateState {
        case .checking, .installing: return true
        default: return false
        }
    }

    @ViewBuilder
    private var updateStatusSummaryView: some View {
        switch store.updateState {
        case .idle:
            EmptyView()
        case .checking:
            Text("Checking…")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        case .upToDate(let v):
            HStack(spacing: 3) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.green)
                Text("Up to date (v\(v.description))")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        case .available(let release):
            Button {
                Task { await store.installAvailableUpdate() }
            } label: {
                Text("Install v\(release.version.description)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(red: 0.09, green: 0.62, blue: 0.84), in: Capsule())
            }
            .buttonStyle(.plain)
        case .installing(let stage):
            Text(stage)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        case .failed(let msg):
            Text(msg)
                .font(.system(size: 9.5))
                .foregroundStyle(.orange)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
        }
    }
}
