import Foundation

public enum QuotaFormatting {
    /// Formats a 0.0...1.0 remaining fraction into a clean percentage string (e.g., "88%", "8.0%", "100%").
    public static func percentString(_ fraction: Double) -> String {
        let pct = min(max(fraction, 0), 1) * 100.0
        if pct >= 99.95 { return "100%" }
        if pct < 10.0 && pct > 0.05 {
            return String(format: "%.1f%%", pct)
        }
        return "\(Int(pct.rounded()))%"
    }

    /// Formats a reset timestamp relative to `now`, e.g., "in 32m · 16:20" or "in 6d 1h · Dec 25, 17:21".
    public static func resetDescription(
        for resetAt: Date?,
        statusText: String? = nil,
        windowKind: QuotaWindowKind,
        now: Date = Date()
    ) -> String {
        guard let resetAt else {
            return statusText ?? "Quota available"
        }

        let interval = resetAt.timeIntervalSince(now)
        if interval <= 30 {
            return "Refreshing soon"
        }

        let relative = relativeDuration(seconds: interval)
        let wallClock = wallClockString(for: resetAt, windowKind: windowKind, now: now)
        return "in \(relative) · \(wallClock)"
    }

    public static func relativeDuration(seconds: TimeInterval) -> String {
        let totalMinutes = max(1, Int((seconds / 60.0).rounded()))
        let days = totalMinutes / 1440
        let hours = (totalMinutes % 1440) / 60
        let mins = totalMinutes % 60

        if days > 0 {
            return hours > 0 ? "\(days)d \(hours)h" : "\(days)d"
        }
        if hours > 0 {
            return mins > 0 ? "\(hours)h \(mins)m" : "\(hours)h"
        }
        return "\(mins)m"
    }

    private static func wallClockString(for date: Date, windowKind: QuotaWindowKind, now: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let calendar = Calendar.current
        if windowKind == .shortTerm && calendar.isDate(date, inSameDayAs: now) {
            formatter.dateFormat = "HH:mm"
        } else if date.timeIntervalSince(now) < 86400 {
            formatter.dateFormat = "HH:mm"
        } else {
            formatter.dateFormat = "MMM d, HH:mm"
        }
        return formatter.string(from: date)
    }

    public static func updatedAgoString(since date: Date?, now: Date = Date()) -> String {
        guard let date else { return "Never updated" }
        let secs = max(0, Int(now.timeIntervalSince(date)))
        if secs < 15 { return "Updated just now" }
        if secs < 60 { return "Updated \(secs)s ago" }
        let mins = secs / 60
        if mins < 60 { return "Updated \(mins)m ago" }
        let hours = mins / 60
        return "Updated \(hours)h ago"
    }

    public static func nextUpdateString(at date: Date?) -> String? {
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return "next update at: \(formatter.string(from: date))"
    }

    public static func updatedStatusString(
        lastUpdated: Date?,
        nextUpdate: Date?,
        now: Date = Date()
    ) -> String {
        let base = updatedAgoString(since: lastUpdated, now: now)
        guard let next = nextUpdateString(at: nextUpdate) else {
            return base
        }
        return "\(base) · \(next)"
    }

    /// Builds a concise, multi-line rollover tooltip string for the macOS menu bar icon.
    public static func menuBarTooltip(
        snapshots: [AgentQuotaSnapshot],
        summary: AggregatedQuotaSummary,
        menuBarDisplayStyle: MenuBarDisplayStyle = .singleIcon,
        criticalThresholdPercent: Int = 10,
        lastUpdated: Date? = nil,
        now: Date = Date()
    ) -> String {
        var lines: [String] = []

        switch summary.menuBarPresentation {
        case .readyCapsule:
            let hasEarly = summary.readyNotifications.contains(where: \.isEarlyReset)
            lines.append(hasEarly ? "✦ Surprise Quota Reset!" : "✓ Quota Ready Again")
            for item in summary.readyNotifications {
                if item.isEarlyReset, let prev = item.previousFraction {
                    lines.append("Early reset: \(item.agent.displayName) (\(item.accountBadge)) \(item.windowKind.shortBadge) · \(percentString(prev)) → \(percentString(item.remainingFraction))")
                } else if item.isEarlyReset {
                    lines.append("Early reset: \(item.agent.displayName) (\(item.accountBadge)) \(item.windowKind.shortBadge) · \(percentString(item.remainingFraction))")
                } else {
                    lines.append("Ready: \(item.agent.displayName) (\(item.accountBadge)) \(item.windowKind.shortBadge) · \(percentString(item.remainingFraction))")
                }
            }
        case .criticalCapsule:
            lines.append("⚠ Low Quota Alert (≤\(criticalThresholdPercent)%)")
        case .bars:
            if !summary.depletedAlerts.isEmpty {
                lines.append("CodeAgents Quota Monitor · Depleted (0%)")
            } else {
                switch summary.overallSeverity {
                case .healthy:
                    lines.append("CodeAgents Quota Monitor · Healthy")
                case .warning:
                    lines.append("CodeAgents Quota Monitor · Low Quota (≤25%)")
                case .critical:
                    lines.append("CodeAgents Quota Monitor · Low Quota (≤\(criticalThresholdPercent)%)")
                }
            }

            let activeStats = summary.agentStats.filter(\.isActive)
            if !activeStats.isEmpty {
                let columns = menuBarDisplayStyle == .singleIcon ? activeStats.prefix(3) : activeStats[...]
                let order = columns.map(\.agent.shortCode).joined(separator: " | ")
                switch menuBarDisplayStyle {
                case .singleIcon:
                    lines.append("Bars: Top 5h · Bottom 7d (\(order))")
                case .allAgents:
                    lines.append("Layout: Top 5h · Bottom 7d (\(order))")
                }
            }
        }

        if snapshots.isEmpty {
            if lastUpdated == nil {
                lines.append("Fetching local agent quotas…")
            } else {
                lines.append("No active coding agent accounts")
                lines.append("Click for details")
            }
            return lines.joined(separator: "\n")
        }

        for snap in snapshots {
            let planSuffix: String
            if let plan = snap.account?.planBadge, !plan.isEmpty, snap.status.isActive {
                planSuffix = " (\(plan))"
            } else {
                planSuffix = ""
            }

            switch snap.status {
            case .active:
                let shortPct = snap.lowestRemaining(for: .shortTerm).map { percentString($0) }
                let weeklyPct = snap.lowestRemaining(for: .weekly).map { percentString($0) }
                var parts: [String] = []
                if let shortPct { parts.append("5h \(shortPct)") }
                if let weeklyPct { parts.append("7d \(weeklyPct)") }
                let detail = parts.isEmpty ? "Signed in" : parts.joined(separator: " · ")
                lines.append("\(snap.agent.displayName)\(planSuffix): \(detail)")
            case .inactive(let reason):
                lines.append("\(snap.agent.displayName): \(reason)")
            case .cliMissing(let detectedApp):
                lines.append("\(snap.agent.displayName): \(detectedApp) found · install \(snap.agent.cliName) CLI")
            case .notInstalled:
                lines.append("\(snap.agent.displayName): Not installed")
            case .error:
                lines.append("\(snap.agent.displayName): Error reading quota")
            }
        }

        if let lastUpdated {
            lines.append(updatedAgoString(since: lastUpdated, now: now))
        }

        return lines.joined(separator: "\n")
    }
}
