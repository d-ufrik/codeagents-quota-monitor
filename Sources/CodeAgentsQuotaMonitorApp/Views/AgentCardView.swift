import AppKit
import QuotaMonitorCore
import SwiftUI

struct AgentCardView: View {
    let snapshot: AgentQuotaSnapshot
    let criticalThreshold: Double
    let now: Date
    var isWatchingForReady: (String) -> Bool = { _ in false }
    var onToggleWatchForReady: ((String) -> Void)? = nil
    @State private var showingBonusInfo: Bool

    init(
        snapshot: AgentQuotaSnapshot,
        criticalThreshold: Double,
        now: Date,
        isWatchingForReady: @escaping (String) -> Bool = { _ in false },
        onToggleWatchForReady: ((String) -> Void)? = nil,
        initialShowBonusInfo: Bool = false
    ) {
        self.snapshot = snapshot
        self.criticalThreshold = criticalThreshold
        self.now = now
        self.isWatchingForReady = isWatchingForReady
        self.onToggleWatchForReady = onToggleWatchForReady
        self._showingBonusInfo = State(initialValue: initialShowBonusInfo)
    }

    private var accentColor: Color {
        switch snapshot.agent {
        case .antigravity: return Color(red: 0.26, green: 0.52, blue: 0.96)
        case .codex: return Color(red: 0.10, green: 0.68, blue: 0.55)
        case .claude: return Color(red: 0.85, green: 0.47, blue: 0.28)
        }
    }

    private var severity: QuotaSeverity {
        snapshot.highestSeverity(criticalThreshold: criticalThreshold)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerView

            switch snapshot.status {
            case .active:
                if snapshot.groups.isEmpty {
                    Text("Signed in · No rolling quota limits reported")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(snapshot.groups) { group in
                            groupView(group)
                        }
                    }
                }

                if let bonus = snapshot.bonusBadge {
                    bonusCreditSection(label: bonus, info: snapshot.bonusInfo)
                }

            case .inactive(let reason):
                HStack(spacing: 6) {
                    Image(systemName: "person.crop.circle.badge.xmark")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("\(reason) · Run `\(snapshot.agent.cliName) auth login`")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

            case .cliMissing(let detectedApp):
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(accentColor)
                            .padding(.top, 1)
                        Text("\(detectedApp) is installed, but quota monitoring requires the **\(snapshot.agent.cliName)** CLI.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button {
                        NSWorkspace.shared.open(snapshot.agent.cliDocsURL)
                    } label: {
                        HStack(spacing: 4) {
                            Text(snapshot.agent.cliDocsLabel)
                                .font(.system(size: 10.5, weight: .semibold))
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(accentColor.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

            case .notInstalled:
                HStack(spacing: 6) {
                    Image(systemName: "terminal")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("CLI `\(snapshot.agent.cliName)` not found locally")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button {
                        NSWorkspace.shared.open(snapshot.agent.cliDocsURL)
                    } label: {
                        HStack(spacing: 2.5) {
                            Text("Docs")
                                .font(.system(size: 9.5, weight: .semibold))
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 8, weight: .bold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

            case .error(let message):
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(snapshot.status.isActive ? 0.045 : 0.025))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    severity == .critical
                        ? Color.red.opacity(0.45)
                        : Color.primary.opacity(0.08),
                    lineWidth: severity == .critical ? 1.2 : 1.0
                )
        )
    }

    private var headerView: some View {
        HStack(alignment: .top, spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(accentColor.opacity(snapshot.status.isActive ? 0.16 : 0.08))
                    .frame(width: 28, height: 28)
                Image(systemName: snapshot.agent.symbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(snapshot.status.isActive ? accentColor : .secondary)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(snapshot.agent.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(snapshot.status.isActive ? .primary : .secondary)

                    Spacer(minLength: 4)

                    if let account = snapshot.account {
                        accountBadgesView(account)
                    } else if case .cliMissing = snapshot.status {
                        badgePill(text: "CLI Required", tint: accentColor)
                    } else if !snapshot.status.isActive {
                        badgePill(text: "Inactive", tint: .secondary)
                    }
                }

                if let email = snapshot.account?.email, !email.isEmpty {
                    Text(email)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                if let detail = snapshot.account?.detailNote, !detail.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "cpu")
                            .font(.system(size: 9))
                        Text(detail)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func accountBadgesView(_ account: AccountInfo) -> some View {
        HStack(spacing: 4) {
            badgePill(text: account.accountType, tint: snapshot.status.isActive ? accentColor : .secondary)
            if let plan = account.planBadge, !plan.isEmpty {
                badgePill(
                    text: plan,
                    tint: snapshot.status.isActive ? Color(red: 0.48, green: 0.36, blue: 0.88) : .secondary,
                    filled: snapshot.status.isActive
                )
            }
        }
    }

    private func badgePill(text: String, tint: Color, filled: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(filled ? .white : tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                filled ? tint.opacity(0.88) : tint.opacity(0.12),
                in: Capsule()
            )
            .lineLimit(1)
    }

    @ViewBuilder
    private func groupView(_ group: QuotaGroup) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if snapshot.groups.count > 1 {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(group.name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.88))
                    if let subtitle = group.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }

            VStack(spacing: 5.5) {
                ForEach(group.buckets) { bucket in
                    let alertID = QuotaAlertItem.makeID(agent: snapshot.agent, groupName: group.name, bucketID: bucket.id)
                    QuotaBucketRowView(
                        bucket: bucket,
                        criticalThreshold: criticalThreshold,
                        now: now,
                        isWatchingForReady: isWatchingForReady(alertID),
                        onToggleWatchForReady: onToggleWatchForReady.map { handler in
                            { handler(alertID) }
                        }
                    )
                }
            }
        }
        .padding(.top, snapshot.groups.count > 1 ? 2 : 0)
    }

    @ViewBuilder
    private func bonusCreditSection(label: String, info: BonusCreditInfo?) -> some View {
        let resolvedInfo = info ?? BonusCreditInfo(
            label: label,
            title: "Free Quota Reset Credit",
            summary: "Instantly restores your 5h and Weekly limits back to 100% when redeemed.",
            howToUse: "Run /usage in Codex CLI → Redeem reset, or open Usage settings."
        )

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showingBonusInfo.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "gift.fill")
                            .font(.system(size: 9.5))
                        Text(label)
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(.green)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.green.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showingBonusInfo.toggle()
                    }
                } label: {
                    Image(systemName: showingBonusInfo ? "info.circle.fill" : "info.circle")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(showingBonusInfo ? .green : .secondary)
                        .frame(width: 18, height: 18)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("\(resolvedInfo.title) — \(resolvedInfo.howToUse)")
            }

            if showingBonusInfo {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(resolvedInfo.title)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.primary)
                        Spacer(minLength: 4)
                        if let expiresAt = resolvedInfo.expiresAt {
                            Text(expiryText(for: expiresAt))
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.orange)
                        }
                    }

                    Text(resolvedInfo.summary)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(resolvedInfo.howToUse)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)

                    if let url = resolvedInfo.actionURL {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            HStack(spacing: 3.5) {
                                Text(resolvedInfo.actionLabel ?? "Open Usage Settings")
                                    .font(.system(size: 10, weight: .semibold))
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 8.5, weight: .bold))
                            }
                            .foregroundStyle(.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Color.green.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 1)
                    }
                }
                .padding(8.5)
                .background(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(Color.green.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .stroke(Color.green.opacity(0.24), lineWidth: 0.85)
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func expiryText(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d"
        return "Expires \(formatter.string(from: date))"
    }
}
