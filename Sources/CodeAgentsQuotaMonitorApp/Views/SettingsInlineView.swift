import AppKit
import QuotaMonitorCore
import SwiftUI

struct SettingsInlineView: View {
    @Bindable var store: QuotaStore
    let onDone: () -> Void
    @State private var portDraft: String

    private let intervals: [(label: String, seconds: Int)] = [
        ("1m", 60),
        ("3m", 180),
        ("5m", 300),
        ("10m", 600)
    ]

    init(store: QuotaStore, onDone: @escaping () -> Void) {
        self.store = store
        self.onDone = onDone
        self._portDraft = State(initialValue: String(store.localAPIPort))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack {
                Text("Preferences")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                Button {
                    onDone()
                } label: {
                    Text("Done")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 3.5)
                        .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)

            // 1. Agent Skill & Local API (Top priority)
            settingsCard(title: "AGENT SKILL & LOCAL API") {
                apiStatusBadge
            } content: {
                // Skill Install / Sync Row
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("agent-quotas skill")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(skillStatusText)
                            .font(.system(size: 9.5))
                            .foregroundStyle(skillStatusColor)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Button {
                        store.installOrRepairSkill()
                    } label: {
                        Text(skillButtonLabel)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(skillButtonForeground)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(skillButtonBackground, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                cardDivider

                // Local API Toggle (right-aligned)
                settingsToggleRow(
                    title: "Serve live quotas on 127.0.0.1",
                    subtitle: nil,
                    isOn: $store.localAPIEnabled
                )

                // Port Row (right-aligned input + Apply)
                HStack(spacing: 6) {
                    Text("API port")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.primary.opacity(0.9))
                    Spacer(minLength: 8)
                    TextField("47821", text: $portDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                        .multilineTextAlignment(.trailing)
                        .frame(width: 68)
                    Button {
                        applyPortDraft()
                    } label: {
                        Text("Apply")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3.5)
                            .background(Color.accentColor, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if let msg = store.skillActionMessage {
                    Text(msg)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // 2. Display & Alerts
            settingsCard(title: "DISPLAY & ALERTS") {
                EmptyView()
            } content: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Menu bar icon")
                            .font(.system(size: 11.5))
                        Spacer(minLength: 8)
                        Picker("", selection: $store.menuBarDisplayStyle) {
                            ForEach(MenuBarDisplayStyle.allCases) { style in
                                Text(style.rawValue).tag(style)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 172)
                    }
                }

                HStack {
                    Text("Auto-refresh")
                        .font(.system(size: 11.5))
                    Spacer(minLength: 8)
                    Picker("", selection: $store.refreshIntervalSeconds) {
                        ForEach(intervals, id: \.seconds) { item in
                            Text(item.label).tag(item.seconds)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 172)
                }

                HStack {
                    Text("Low-quota alert")
                        .font(.system(size: 11.5))
                    Spacer(minLength: 8)
                    Picker("", selection: $store.criticalThresholdPercent) {
                        Text("10%").tag(10)
                        Text("15%").tag(15)
                        Text("20%").tag(20)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 172)
                }

                cardDivider

                settingsToggleRow(
                    title: "Notify when depleted resets",
                    subtitle: "Green Ready capsule · clears on click or 15 min",
                    isOn: $store.autoNotifyWhenReady
                )

                settingsToggleRow(
                    title: "Notify on surprise early resets",
                    subtitle: "Teal Reset! capsule when reset arrives early",
                    isOn: $store.notifyOnEarlyResets
                )

                settingsToggleRow(
                    title: "Show inactive agents",
                    subtitle: nil,
                    isOn: $store.showInactiveAgents
                )
            }

            // 3. Updates
            settingsCard(title: "UPDATES") {
                Text("v\(store.currentVersion.description)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)
            } content: {
                settingsToggleRow(
                    title: "Check for updates automatically",
                    subtitle: nil,
                    isOn: $store.automaticallyCheckForUpdates
                )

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
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.09), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isUpdateBusy)

                    Spacer(minLength: 4)

                    updateStatusSummaryView
                }
            }

            // 4. Icon Preview Mode
            settingsCard(title: "ICON PREVIEW") {
                EmptyView()
            } content: {
                Picker("", selection: $store.simulationMode) {
                    ForEach(PreviewAlertSimulation.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Reusable Layout Helpers

    private func settingsCard<HeaderRight: View, Content: View>(
        title: String,
        @ViewBuilder headerRight: () -> HeaderRight,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)
                Spacer()
                headerRight()
            }
            .padding(.bottom, 1)

            content()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9.5)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func settingsToggleRow(
        title: String,
        subtitle: String?,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.primary.opacity(0.92))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private var cardDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 1)
            .padding(.vertical, 1)
    }

    private func applyPortDraft() {
        if let parsed = Int(portDraft.trimmingCharacters(in: .whitespaces)) {
            if store.applyLocalAPIPort(parsed) {
                portDraft = String(store.localAPIPort)
            }
        } else {
            store.skillActionMessage = "Enter a valid port number (1024–65535)."
        }
    }

    private var isUpdateBusy: Bool {
        switch store.updateState {
        case .checking, .installing: return true
        default: return false
        }
    }

    // MARK: - Status Badges & Labels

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
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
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

    @ViewBuilder
    private var apiStatusBadge: some View {
        switch store.localAPIState {
        case .running(let port):
            HStack(spacing: 4) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 5.5, height: 5.5)
                Text(":\(String(port))")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.green)
            }
        case .stopped:
            Text("Stopped")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.tertiary)
        case .failed:
            Text("Port Error")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.orange)
        }
    }

    private var skillStatusText: String {
        switch store.skillStatus {
        case .notInstalled:
            return "Not installed in ~/.agents/skills/"
        case .installed(let port):
            return "Installed · synced to :\(port)"
        case .portOutOfSync(let configured, let expected):
            return "Out of sync (:\(configured) → :\(expected))"
        }
    }

    private var skillStatusColor: Color {
        switch store.skillStatus {
        case .notInstalled: return .secondary
        case .installed: return .green
        case .portOutOfSync: return .orange
        }
    }

    private var skillButtonLabel: String {
        switch store.skillStatus {
        case .notInstalled: return "Install Skill"
        case .installed: return "Reinstall"
        case .portOutOfSync: return "Sync Port"
        }
    }

    private var skillButtonForeground: Color {
        switch store.skillStatus {
        case .installed: return .primary
        case .notInstalled, .portOutOfSync: return .white
        }
    }

    private var skillButtonBackground: Color {
        switch store.skillStatus {
        case .notInstalled: return Color(red: 0.44, green: 0.36, blue: 0.88)
        case .installed: return Color.primary.opacity(0.11)
        case .portOutOfSync: return Color.orange
        }
    }
}
