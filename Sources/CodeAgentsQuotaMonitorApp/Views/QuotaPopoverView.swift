import AppKit
import QuotaMonitorCore
import SwiftUI

struct QuotaPopoverView: View {
    @Bindable var store: QuotaStore
    /// Optional fixed clock used only by headless preview rendering; nil uses live wall-clock time.
    var fixedNow: Date? = nil
    /// Used only by headless preview rendering to verify the expanded bonus credit info card.
    var expandBonusInfoForPreview: Bool = false
    /// Used only by headless preview rendering to open inline Preferences.
    var showSettingsInitially: Bool = false
    @State private var showingSettings: Bool

    init(
        store: QuotaStore,
        fixedNow: Date? = nil,
        expandBonusInfoForPreview: Bool = false,
        showSettingsInitially: Bool = false
    ) {
        self.store = store
        self.fixedNow = fixedNow
        self.expandBonusInfoForPreview = expandBonusInfoForPreview
        self.showSettingsInitially = showSettingsInitially
        self._showingSettings = State(initialValue: showSettingsInitially)
    }

    private var summary: AggregatedQuotaSummary {
        store.summary
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let currentNow = fixedNow ?? context.date
            content(now: currentNow)
        }
    }

    private func content(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            topHeaderBar

            updateBannerIfNeeded

            if !showingSettings && store.shouldShowOneTimeSkillPrompt {
                skillInstallBanner
            }

            if !summary.readyNotifications.isEmpty {
                readyAgainBanner
            }

            if !summary.activeCriticalBannerAlerts.isEmpty {
                criticalAlertBanner
            }

            if !store.visibleDepletedBannerAlerts.isEmpty {
                depletedStatusStrip(now: now)
            }

            if showingSettings {
                SettingsInlineView(store: store) {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showingSettings = false
                    }
                }
            } else {
                legendStrip

                if store.visibleSnapshots.isEmpty && store.isRefreshing {
                    loadingPlaceholder
                } else if store.visibleSnapshots.isEmpty {
                    emptyStateCard
                } else {
                    VStack(spacing: 9) {
                        ForEach(store.visibleSnapshots) { snapshot in
                            AgentCardView(
                                snapshot: snapshot,
                                criticalThreshold: store.criticalThresholdFraction,
                                now: now,
                                isWatchingForReady: { store.isWatchingForReady(alertID: $0) },
                                onToggleWatchForReady: { store.toggleWatchForReady(alertID: $0) },
                                initialShowBonusInfo: expandBonusInfoForPreview
                            )
                        }
                    }
                }
            }

            footerBar(now: now)
        }
        .padding(14)
        .frame(width: 382)
    }

    private var topHeaderBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Agent Quotas")
                        .font(.system(size: 14.5, weight: .bold))
                    statusPill
                }
                if store.simulationMode != .off {
                    Text("Previewing \(store.simulationMode.rawValue) state")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(store.simulationMode == .readyAgain ? Color(red: 0.14, green: 0.72, blue: 0.40) : .red)
                }
            }

            Spacer()

            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
                    .animation(
                        store.isRefreshing
                            ? .linear(duration: 0.9).repeatForever(autoreverses: false)
                            : .default,
                        value: store.isRefreshing
                    )
                    .frame(width: 24, height: 24)
                    .background(Color.primary.opacity(0.07), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Refresh quotas now")
            .disabled(store.isRefreshing)

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    showingSettings.toggle()
                    if showingSettings {
                        store.refreshSkillStatus()
                    }
                }
            } label: {
                Image(systemName: showingSettings ? "xmark" : "slider.horizontal.3")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.primary.opacity(0.07), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Preferences")
        }
    }

    private var statusPill: some View {
        let (label, color): (String, Color) = {
            if summary.activeAgentCount == 0 {
                return ("Setup", Color(red: 0.32, green: 0.56, blue: 0.92))
            }
            switch summary.menuBarPresentation {
            case .readyCapsule:
                let isEarly = summary.primaryReadyNotification?.isEarlyReset == true
                return (
                    isEarly ? "Reset!" : "Ready!",
                    isEarly ? Color(red: 0.06, green: 0.72, blue: 0.58) : Color(red: 0.12, green: 0.72, blue: 0.38)
                )
            case .criticalCapsule:
                return ("Alert ≤\(store.criticalThresholdPercent)%", Color(red: 0.88, green: 0.18, blue: 0.18))
            case .bars:
                if !summary.depletedAlerts.isEmpty {
                    return ("Depleted", Color(red: 0.88, green: 0.34, blue: 0.30))
                }
                switch summary.overallSeverity {
                case .healthy:
                    return ("Healthy", Color(red: 0.16, green: 0.72, blue: 0.42))
                case .warning:
                    return ("Low ≤25%", Color(red: 0.95, green: 0.60, blue: 0.08))
                case .critical:
                    return ("Low ≤\(store.criticalThresholdPercent)%", Color(red: 0.88, green: 0.18, blue: 0.18))
                }
            }
        }()

        return HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(color.opacity(0.14), in: Capsule())
    }

    @ViewBuilder
    private var updateBannerIfNeeded: some View {
        switch store.updateState {
        case .available(let release):
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 0.09, green: 0.72, blue: 0.86))

                VStack(alignment: .leading, spacing: 1.5) {
                    Text("Update Available · v\(release.version.description)")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Verified via GitHub SHA-256")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                Button {
                    NSWorkspace.shared.open(release.releasePageURL)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("View release notes on GitHub")

                Button {
                    Task { await store.installAvailableUpdate() }
                } label: {
                    Text("Update")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color(red: 0.09, green: 0.62, blue: 0.84), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: 0.09, green: 0.62, blue: 0.84).opacity(0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color(red: 0.09, green: 0.62, blue: 0.84).opacity(0.35), lineWidth: 1)
            )

        case .installing(let stage):
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(stage)
                    .font(.system(size: 11, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )

        default:
            EmptyView()
        }
    }

    private var skillInstallBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Color(red: 0.44, green: 0.36, blue: 0.88))

            VStack(alignment: .leading, spacing: 1.5) {
                Text("Install agent-quotas Skill")
                    .font(.system(size: 11, weight: .semibold))
                Text("Live quotas for agents on :\(String(store.localAPIPort))")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    store.dismissOneTimeSkillPrompt()
                }
            } label: {
                Text("Later")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(Color.primary.opacity(0.07), in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    store.installOrRepairSkill()
                }
            } label: {
                Text("Install")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(Color(red: 0.44, green: 0.36, blue: 0.88), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(red: 0.44, green: 0.36, blue: 0.88).opacity(0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color(red: 0.44, green: 0.36, blue: 0.88).opacity(0.30), lineWidth: 1)
        )
    }

    private var readyAgainBanner: some View {
        let hasEarlyReset = summary.readyNotifications.contains(where: \.isEarlyReset)
        let bannerGradient = hasEarlyReset
            ? Color(red: 0.05, green: 0.59, blue: 0.49).gradient
            : Color(red: 0.09, green: 0.62, blue: 0.33).gradient

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: hasEarlyReset ? "sparkles" : "checkmark.circle.fill")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(.white)
                Text(hasEarlyReset ? "Surprise Quota Reset!" : "Quota Ready Again")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        store.dismissAllReadyNotifications()
                    }
                } label: {
                    Text("Got it")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Color.white.opacity(0.24), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            ForEach(summary.readyNotifications) { item in
                HStack(spacing: 6) {
                    Text("\(item.agent.displayName) (\(item.accountBadge))")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(item.windowKind.displayLabel)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.white.opacity(0.22), in: Capsule())
                    Spacer(minLength: 4)
                    if item.isEarlyReset, let prev = item.previousFraction {
                        Text("\(QuotaFormatting.percentString(prev)) → \(QuotaFormatting.percentString(item.remainingFraction))")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    } else {
                        Text(QuotaFormatting.percentString(item.remainingFraction))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(bannerGradient)
        )
    }

    private var criticalAlertBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                Text("Quota Reaching ≤\(store.criticalThresholdPercent)%")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        store.dismissAllActiveCriticalAlerts()
                    }
                } label: {
                    Text("Dismiss")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.white.opacity(0.22), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Hide red taskbar badge and return to live agent bars")
            }

            ForEach(summary.activeCriticalBannerAlerts) { alert in
                let watching = store.isWatchingForReady(alertID: alert.id)
                HStack(spacing: 6) {
                    Text("\(alert.agent.displayName) (\(alert.accountBadge))")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(alert.bucket.windowKind.shortBadge)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.white.opacity(0.22), in: Capsule())
                    Spacer(minLength: 4)
                    Button {
                        store.toggleWatchForReady(alertID: alert.id)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: watching ? "bell.badge.fill" : "bell")
                                .font(.system(size: 9, weight: .semibold))
                            Text(watching ? "Watching" : "Notify")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            watching ? Color(red: 0.10, green: 0.65, blue: 0.35) : Color.white.opacity(0.18),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Show a green Ready badge in the menu bar when this quota resets")

                    Text(QuotaFormatting.percentString(alert.bucket.remainingFraction))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(red: 0.84, green: 0.16, blue: 0.18).gradient)
        )
    }

    private func depletedStatusStrip(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "hourglass.bottomhalf.filled")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.92, green: 0.36, blue: 0.34))
                Text("Quota Depleted · Menu bar showing live bars")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.9))
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        for alert in store.visibleDepletedBannerAlerts {
                            store.dismissDepletedBanner(id: alert.id)
                        }
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Hide this notice")
            }

            ForEach(store.visibleDepletedBannerAlerts) { alert in
                let watching = store.isWatchingForReady(alertID: alert.id)
                HStack(spacing: 6) {
                    Text("\(alert.agent.displayName) · \(alert.bucket.windowKind.shortBadge)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)

                    if let resetAt = alert.bucket.resetAt {
                        Text(QuotaFormatting.resetDescription(for: resetAt, windowKind: alert.bucket.windowKind, now: now))
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button {
                        store.toggleWatchForReady(alertID: alert.id)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: watching ? "bell.badge.fill" : "bell")
                                .font(.system(size: 9, weight: .semibold))
                            Text(watching ? "Notify on reset" : "Notify when ready")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(
                            watching
                                ? Color(red: 0.14, green: 0.78, blue: 0.44)
                                : .secondary
                        )
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(
                            watching
                                ? Color(red: 0.14, green: 0.72, blue: 0.40).opacity(0.16)
                                : Color.primary.opacity(0.08),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    watching
                                        ? Color(red: 0.14, green: 0.78, blue: 0.44).opacity(0.45)
                                        : Color.clear,
                                    lineWidth: 0.75
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Show a green Ready badge in the menu bar when this quota becomes usable again")
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.red.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.red.opacity(0.28), lineWidth: 1)
        )
    }

    private var legendStrip: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Image(systemName: QuotaWindowKind.shortTerm.symbolName)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.08, green: 0.58, blue: 0.76))
                Text("5h / Daily Rolling")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 4) {
                Image(systemName: QuotaWindowKind.weekly.symbolName)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.44, green: 0.36, blue: 0.86))
                Text("Weekly Cap")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text("Alert ≤\(store.criticalThresholdPercent)%")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 2)
    }

    private var loadingPlaceholder: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("Fetching local agent quotas…")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var emptyStateCard: some View {
        let installedCount = store.displayedSnapshots.filter {
            if case .notInstalled = $0.status { return false }
            return true
        }.count

        return VStack(spacing: 8) {
            Image(systemName: installedCount == 0 ? "terminal" : "person.crop.circle.badge.questionmark")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.secondary)

            Text(installedCount == 0 ? "No Local Coding Agent CLIs Found" : "No Active Agent Accounts")
                .font(.system(size: 12.5, weight: .semibold))

            Text(
                installedCount == 0
                    ? "Install and sign in to Antigravity (agy), Codex (codex), or Claude Code (claude) — quotas will appear here automatically."
                    : "Detected \(installedCount) local CLI(s), but none are currently signed in."
            )
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            if installedCount > 0 && !store.showInactiveAgents {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        store.showInactiveAgents = true
                    }
                } label: {
                    Text("Show Inactive Agents")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func footerBar(now: Date) -> some View {
        HStack {
            Text(QuotaFormatting.updatedStatusString(lastUpdated: store.lastUpdated, nextUpdate: store.nextUpdateAt, now: now))
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .lineLimit(1)

            Spacer()

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Text("Quit")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("q")
        }
        .padding(.top, 2)
    }
}
