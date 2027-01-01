import Foundation

/// Supported local coding agent providers.
public enum AgentKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case antigravity
    case codex
    case claude

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .codex: return "Codex"
        case .claude: return "Claude Code"
        }
    }

    /// Single-character monogram rendered beside each agent's dual bars in the menu bar.
    public var menuBarMonogram: String {
        switch self {
        case .antigravity: return "A"
        case .codex: return "C"
        case .claude: return "L"
        }
    }

    /// Compact 3-character code used in the menu bar critical alert pill.
    public var shortCode: String {
        switch self {
        case .antigravity: return "AGY"
        case .codex: return "CDX"
        case .claude: return "CLD"
        }
    }

    public var cliName: String {
        switch self {
        case .antigravity: return "agy"
        case .codex: return "codex"
        case .claude: return "claude"
        }
    }

    public var symbolName: String {
        switch self {
        case .antigravity: return "sparkles"
        case .codex: return "terminal.fill"
        case .claude: return "brain.head.profile"
        }
    }

    /// Official documentation URL for installing this agent's CLI.
    public var cliDocsURL: URL {
        switch self {
        case .antigravity:
            return URL(string: "https://antigravity.google/docs/cli/reference")!
        case .codex:
            return URL(string: "https://developers.openai.com/codex/cli")!
        case .claude:
            return URL(string: "https://docs.anthropic.com/en/docs/claude-code/overview")!
        }
    }

    public var cliDocsLabel: String {
        switch self {
        case .antigravity: return "Get Antigravity CLI"
        case .codex: return "Get Codex CLI"
        case .claude: return "Get Claude Code"
        }
    }

    /// macOS desktop app bundles that indicate the user uses this agent even if the CLI isn't installed yet.
    public var companionDesktopApps: [String] {
        switch self {
        case .antigravity: return ["Antigravity.app"]
        case .codex: return ["Codex.app", "ChatGPT.app"]
        case .claude: return ["Claude.app"]
        }
    }
}

/// Time horizon of a quota bucket so the UI and menu bar clearly distinguish
/// short-term (5-hour / daily rolling) limits from weekly limits.
public enum QuotaWindowKind: String, Codable, Sendable, Hashable, CaseIterable {
    case shortTerm // 5h rolling / daily quota
    case weekly    // 7-day weekly quota
    case other

    public var shortBadge: String {
        switch self {
        case .shortTerm: return "5h"
        case .weekly: return "7d"
        case .other: return "Quota"
        }
    }

    public var displayLabel: String {
        switch self {
        case .shortTerm: return "5h / Daily"
        case .weekly: return "Weekly"
        case .other: return "Usage"
        }
    }

    public var symbolName: String {
        switch self {
        case .shortTerm: return "clock.fill"
        case .weekly: return "calendar"
        case .other: return "gauge.with.dots.needle.bottom.50percent"
        }
    }

    /// Canonical sort order: short-term (5h/daily) before weekly.
    public var sortRank: Int {
        switch self {
        case .shortTerm: return 0
        case .weekly: return 1
        case .other: return 2
        }
    }
}

/// Health severity derived from remaining quota fraction.
public enum QuotaSeverity: Int, Comparable, Codable, Sendable {
    case healthy = 0   // > 25% remaining
    case warning = 1   // > 10% and <= 25% remaining
    case critical = 2  // <= 10% remaining (triggers taskbar icon alert)

    public static func < (lhs: QuotaSeverity, rhs: QuotaSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public static func from(
        remainingFraction: Double,
        criticalThreshold: Double = 0.10,
        warningThreshold: Double = 0.25
    ) -> QuotaSeverity {
        let clamped = min(max(remainingFraction, 0), 1)
        if clamped <= criticalThreshold + 1e-9 {
            return .critical
        } else if clamped <= warningThreshold + 1e-9 {
            return .warning
        } else {
            return .healthy
        }
    }
}

/// Metadata identifying the local account and subscription / plan tier.
public struct AccountInfo: Codable, Sendable, Equatable {
    public let email: String?
    public let accountType: String       // e.g. "Google OAuth", "ChatGPT", "OpenAI API Key", "Claude OAuth"
    public let planBadge: String?        // e.g. "Google AI", "Enterprise", "Plus", "Pro", "Team"
    public let detailNote: String?       // e.g. "GPT-6-Luna (reasoning high)"

    public init(
        email: String? = nil,
        accountType: String,
        planBadge: String? = nil,
        detailNote: String? = nil
    ) {
        self.email = email
        self.accountType = accountType
        self.planBadge = planBadge
        self.detailNote = detailNote
    }
}

/// A single metered quota bucket (e.g., Gemini Models 5h Limit or Codex Weekly Limit).
public struct QuotaBucket: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let windowKind: QuotaWindowKind
    public let windowDurationMinutes: Int?
    public let remainingFraction: Double   // 0.0 ... 1.0 (remaining capacity, NOT used %)
    public let resetAt: Date?
    public let statusText: String?

    public init(
        id: String,
        title: String,
        windowKind: QuotaWindowKind,
        windowDurationMinutes: Int? = nil,
        remainingFraction: Double,
        resetAt: Date? = nil,
        statusText: String? = nil
    ) {
        self.id = id
        self.title = title
        self.windowKind = windowKind
        self.windowDurationMinutes = windowDurationMinutes
        self.remainingFraction = min(max(remainingFraction, 0.0), 1.0)
        self.resetAt = resetAt
        self.statusText = statusText
    }

    public var remainingPercent: Double {
        remainingFraction * 100.0
    }

    /// True when the bucket is fully depleted (0% remaining).
    public var isDepleted: Bool {
        remainingFraction <= 0.005
    }

    public func severity(criticalThreshold: Double = 0.10) -> QuotaSeverity {
        QuotaSeverity.from(remainingFraction: remainingFraction, criticalThreshold: criticalThreshold)
    }
}

/// A model group inside an agent (e.g., Antigravity's "Gemini Models" and "Claude and GPT models").
public struct QuotaGroup: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let subtitle: String?
    public let buckets: [QuotaBucket]

    public init(
        id: String,
        name: String,
        subtitle: String? = nil,
        buckets: [QuotaBucket]
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.buckets = buckets
    }
}

/// High-level availability status for a local agent.
public enum AgentStatus: Codable, Sendable, Equatable {
    case active
    case inactive(reason: String)
    case cliMissing(detectedApp: String)
    case notInstalled
    case error(message: String)

    public var isActive: Bool {
        if case .active = self { return true }
        return false
    }

    public var isCLIMissingWithDesktopApp: Bool {
        if case .cliMissing = self { return true }
        return false
    }
}

/// Metadata for a bonus quota perk such as Codex's banked free reset credits.
public struct BonusCreditInfo: Codable, Sendable, Equatable {
    public let label: String             // e.g. "1 free reset credit"
    public let title: String             // e.g. "Full reset (Weekly + 5 hr)"
    public let summary: String           // Short explanation of what the credit does
    public let howToUse: String          // Concise instructions on how to redeem it
    public let expiresAt: Date?          // Nearest expiration timestamp, if provided by the CLI
    public let actionURL: URL?           // Direct official settings URL to redeem/manage
    public let actionLabel: String?      // e.g. "Open Usage Settings"

    public init(
        label: String,
        title: String,
        summary: String,
        howToUse: String,
        expiresAt: Date? = nil,
        actionURL: URL? = nil,
        actionLabel: String? = nil
    ) {
        self.label = label
        self.title = title
        self.summary = summary
        self.howToUse = howToUse
        self.expiresAt = expiresAt
        self.actionURL = actionURL
        self.actionLabel = actionLabel
    }
}

/// Complete point-in-time snapshot for one coding agent.
public struct AgentQuotaSnapshot: Codable, Sendable, Equatable, Identifiable {
    public let agent: AgentKind
    public let status: AgentStatus
    public let account: AccountInfo?
    public let groups: [QuotaGroup]
    public let bonusBadge: String?       // e.g. "1 free reset credit"
    public let bonusInfo: BonusCreditInfo?
    public let fetchedAt: Date

    public var id: AgentKind { agent }

    public init(
        agent: AgentKind,
        status: AgentStatus,
        account: AccountInfo? = nil,
        groups: [QuotaGroup] = [],
        bonusBadge: String? = nil,
        bonusInfo: BonusCreditInfo? = nil,
        fetchedAt: Date = Date()
    ) {
        self.agent = agent
        self.status = status
        self.account = account
        self.groups = groups
        self.bonusBadge = bonusBadge ?? bonusInfo?.label
        self.bonusInfo = bonusInfo
        self.fetchedAt = fetchedAt
    }

    public var allBuckets: [QuotaBucket] {
        groups.flatMap(\.buckets)
    }

    public func lowestRemaining(for window: QuotaWindowKind) -> Double? {
        guard status.isActive else { return nil }
        return allBuckets
            .filter { $0.windowKind == window }
            .map(\.remainingFraction)
            .min()
    }

    public func highestSeverity(criticalThreshold: Double = 0.10) -> QuotaSeverity {
        guard status.isActive else { return .healthy }
        return allBuckets
            .map { $0.severity(criticalThreshold: criticalThreshold) }
            .max() ?? .healthy
    }
}

/// Per-agent summary rendered in the macOS menu bar (both All Agents and Single Icon modes).
public struct AgentMenuBarStat: Sendable, Equatable, Identifiable {
    public let agent: AgentKind
    public let isActive: Bool
    public let shortTermFraction: Double?   // Lowest remaining 5h / Daily across this agent's model groups
    public let weeklyFraction: Double?      // Lowest remaining Weekly (7d) across this agent's model groups
    public let shortTermSeverity: QuotaSeverity
    public let weeklySeverity: QuotaSeverity

    public var id: AgentKind { agent }

    public var overallSeverity: QuotaSeverity {
        isActive ? max(shortTermSeverity, weeklySeverity) : .healthy
    }

    public var shortTermDepleted: Bool {
        isActive && (shortTermFraction.map { $0 <= 0.005 } ?? false)
    }

    public var weeklyDepleted: Bool {
        isActive && (weeklyFraction.map { $0 <= 0.005 } ?? false)
    }

    public init(
        agent: AgentKind,
        isActive: Bool = true,
        shortTermFraction: Double?,
        weeklyFraction: Double?,
        shortTermSeverity: QuotaSeverity,
        weeklySeverity: QuotaSeverity
    ) {
        self.agent = agent
        self.isActive = isActive
        self.shortTermFraction = shortTermFraction
        self.weeklyFraction = weeklyFraction
        self.shortTermSeverity = shortTermSeverity
        self.weeklySeverity = weeklySeverity
    }
}

/// Menu bar icon layout mode selectable by the user in Preferences.
public enum MenuBarDisplayStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case singleIcon = "Single Icon"
    case allAgents = "Per-Agent"

    public var id: String { rawValue }

    public var descriptionText: String {
        switch self {
        case .singleIcon:
            return "One compact icon (top = 5h, bottom = 7d; one column per active agent)."
        case .allAgents:
            return "Dedicated labeled 5h & 7d bars side-by-side for each active agent."
        }
    }
}

/// Describes a specific quota bucket that has triggered a low-quota alert.
public struct QuotaAlertItem: Sendable, Equatable, Identifiable {
    public let id: String
    public let agent: AgentKind
    public let accountBadge: String
    public let groupName: String
    public let bucket: QuotaBucket

    public init(
        agent: AgentKind,
        accountBadge: String,
        groupName: String,
        bucket: QuotaBucket
    ) {
        self.id = Self.makeID(agent: agent, groupName: groupName, bucketID: bucket.id)
        self.agent = agent
        self.accountBadge = accountBadge
        self.groupName = groupName
        self.bucket = bucket
    }

    public static func makeID(agent: AgentKind, groupName: String, bucketID: String) -> String {
        "\(agent.rawValue)-\(groupName)-\(bucketID)"
    }
}

/// Tracks the most recent observed state of a quota bucket so surprise early resets can be detected.
public struct QuotaBucketObservation: Sendable, Equatable {
    public let remainingFraction: Double
    public let resetAt: Date?

    public init(remainingFraction: Double, resetAt: Date?) {
        self.remainingFraction = remainingFraction
        self.resetAt = resetAt
    }
}

/// Pure detector for unscheduled mid-day / early full quota resets granted by a provider.
public enum EarlyResetDetector {
    /// Returns true when a bucket jumps significantly back to near-full capacity
    /// well before its previously scheduled expiration timestamp.
    public static func isSurpriseEarlyReset(
        previous: QuotaBucketObservation,
        currentRemainingFraction: Double,
        now: Date = Date(),
        minimumJump: Double = 0.20,
        minimumRestoredFraction: Double = 0.90,
        earlyMarginSeconds: TimeInterval = 10 * 60
    ) -> Bool {
        guard let prevResetAt = previous.resetAt else { return false }
        // Must happen meaningfully before the previously scheduled reset time
        guard now < prevResetAt.addingTimeInterval(-earlyMarginSeconds) else { return false }
        // Must restore a meaningful chunk of quota to near-full / full capacity
        let jump = currentRemainingFraction - previous.remainingFraction
        return jump >= minimumJump && currentRemainingFraction >= minimumRestoredFraction
    }
}

/// Describes a watched low/depleted quota bucket that has reset and is ready to use again,
/// or a surprise early full reset granted by the provider before scheduled expiration.
public struct QuotaReadyItem: Sendable, Equatable, Identifiable {
    /// Automatically expire unclicked ready notifications after 15 minutes.
    public static let defaultLifetime: TimeInterval = 15 * 60

    public let id: String
    public let agent: AgentKind
    public let accountBadge: String
    public let groupName: String
    public let windowKind: QuotaWindowKind
    public let remainingFraction: Double
    public let readyAt: Date
    /// True once the user has clicked the menu bar icon once; immediately restores the normal icon
    /// while still allowing the popover to display the banner for that single visit.
    public let menuBarAcknowledged: Bool
    /// True when the provider granted an unexpected reset before the bucket's scheduled expiration.
    public let isEarlyReset: Bool
    /// Previous remaining fraction observed right before the reset, if known.
    public let previousFraction: Double?

    public init(
        id: String,
        agent: AgentKind,
        accountBadge: String,
        groupName: String,
        windowKind: QuotaWindowKind,
        remainingFraction: Double,
        readyAt: Date = Date(),
        menuBarAcknowledged: Bool = false,
        isEarlyReset: Bool = false,
        previousFraction: Double? = nil
    ) {
        self.id = id
        self.agent = agent
        self.accountBadge = accountBadge
        self.groupName = groupName
        self.windowKind = windowKind
        self.remainingFraction = remainingFraction
        self.readyAt = readyAt
        self.menuBarAcknowledged = menuBarAcknowledged
        self.isEarlyReset = isEarlyReset
        self.previousFraction = previousFraction
    }

    public func isExpired(at now: Date = Date(), lifetime: TimeInterval = QuotaReadyItem.defaultLifetime) -> Bool {
        now.timeIntervalSince(readyAt) >= lifetime
    }

    public func acknowledgingMenuBar() -> QuotaReadyItem {
        QuotaReadyItem(
            id: id,
            agent: agent,
            accountBadge: accountBadge,
            groupName: groupName,
            windowKind: windowKind,
            remainingFraction: remainingFraction,
            readyAt: readyAt,
            menuBarAcknowledged: true,
            isEarlyReset: isEarlyReset,
            previousFraction: previousFraction
        )
    }
}

/// Drives which visual presentation the menu bar icon uses.
public enum MenuBarPresentationMode: Equatable, Sendable {
    case bars
    case criticalCapsule
    case readyCapsule
}

/// Aggregated state computed across all active agents to drive the menu bar icon and header.
public struct AggregatedQuotaSummary: Sendable, Equatable {
    public let overallSeverity: QuotaSeverity
    public let minShortTermFraction: Double?
    public let minWeeklyFraction: Double?
    public let agentStats: [AgentMenuBarStat]
    /// All buckets <= critical threshold (both approaching 1-10% and depleted 0%).
    public let criticalAlerts: [QuotaAlertItem]
    /// Unacknowledged buckets actively approaching depletion (>0% and <= critical threshold).
    public let activeCriticalBannerAlerts: [QuotaAlertItem]
    /// Buckets currently depleted at 0% remaining (shown cleanly without hijacking other agents' bars).
    public let depletedAlerts: [QuotaAlertItem]
    public let warningAlerts: [QuotaAlertItem]
    /// Watched buckets that recovered after depletion/low-quota and are ready again.
    public let readyNotifications: [QuotaReadyItem]
    public let activeAgentCount: Int

    public init(
        overallSeverity: QuotaSeverity,
        minShortTermFraction: Double?,
        minWeeklyFraction: Double?,
        agentStats: [AgentMenuBarStat] = [],
        criticalAlerts: [QuotaAlertItem],
        activeCriticalBannerAlerts: [QuotaAlertItem]? = nil,
        depletedAlerts: [QuotaAlertItem] = [],
        warningAlerts: [QuotaAlertItem],
        readyNotifications: [QuotaReadyItem] = [],
        activeAgentCount: Int
    ) {
        self.overallSeverity = overallSeverity
        self.minShortTermFraction = minShortTermFraction
        self.minWeeklyFraction = minWeeklyFraction
        self.agentStats = agentStats
        self.criticalAlerts = criticalAlerts
        self.activeCriticalBannerAlerts = activeCriticalBannerAlerts ?? criticalAlerts.filter { !$0.bucket.isDepleted }
        self.depletedAlerts = depletedAlerts
        self.warningAlerts = warningAlerts
        self.readyNotifications = readyNotifications
        self.activeAgentCount = activeAgentCount
    }

    /// Most urgent active critical alert (>0% and <= threshold, unacknowledged).
    public var primaryCriticalAlert: QuotaAlertItem? {
        let pool = activeCriticalBannerAlerts.isEmpty ? criticalAlerts : activeCriticalBannerAlerts
        return pool.min { lhs, rhs in
            if abs(lhs.bucket.remainingFraction - rhs.bucket.remainingFraction) > 0.0001 {
                return lhs.bucket.remainingFraction < rhs.bucket.remainingFraction
            }
            return lhs.bucket.windowKind.sortRank < rhs.bucket.windowKind.sortRank
        }
    }

    public var unacknowledgedReadyNotifications: [QuotaReadyItem] {
        readyNotifications.filter { !$0.menuBarAcknowledged }
    }

    public var primaryReadyNotification: QuotaReadyItem? {
        unacknowledgedReadyNotifications.first ?? readyNotifications.first
    }

    /// Determines whether the menu bar renders a red warning capsule, a green ready capsule, or live bars.
    public var menuBarPresentation: MenuBarPresentationMode {
        if !activeCriticalBannerAlerts.isEmpty {
            return .criticalCapsule
        }
        if !unacknowledgedReadyNotifications.isEmpty {
            return .readyCapsule
        }
        return .bars
    }

    public static func compute(
        from snapshots: [AgentQuotaSnapshot],
        criticalThreshold: Double = 0.10,
        warningThreshold: Double = 0.25,
        dismissedAlertIDs: Set<String> = [],
        readyNotifications: [QuotaReadyItem] = [],
        now: Date = Date()
    ) -> AggregatedQuotaSummary {
        let unexpiredReady = readyNotifications.filter { !$0.isExpired(at: now) }
        var minShort: Double?
        var minWeekly: Double?
        var agentStats: [AgentMenuBarStat] = []
        var critical: [QuotaAlertItem] = []
        var activeBannerCritical: [QuotaAlertItem] = []
        var depleted: [QuotaAlertItem] = []
        var warning: [QuotaAlertItem] = []
        var activeCount = 0

        for snap in snapshots {
            guard snap.status.isActive else {
                agentStats.append(
                    AgentMenuBarStat(
                        agent: snap.agent,
                        isActive: false,
                        shortTermFraction: nil,
                        weeklyFraction: nil,
                        shortTermSeverity: .healthy,
                        weeklySeverity: .healthy
                    )
                )
                continue
            }

            activeCount += 1
            let badge = snap.account?.planBadge ?? snap.account?.accountType ?? snap.agent.displayName
            var agentShort: Double?
            var agentWeekly: Double?

            for group in snap.groups {
                for bucket in group.buckets {
                    switch bucket.windowKind {
                    case .shortTerm:
                        minShort = min(minShort ?? 1.0, bucket.remainingFraction)
                        agentShort = min(agentShort ?? 1.0, bucket.remainingFraction)
                    case .weekly:
                        minWeekly = min(minWeekly ?? 1.0, bucket.remainingFraction)
                        agentWeekly = min(agentWeekly ?? 1.0, bucket.remainingFraction)
                    case .other:
                        break
                    }

                    let sev = QuotaSeverity.from(
                        remainingFraction: bucket.remainingFraction,
                        criticalThreshold: criticalThreshold,
                        warningThreshold: warningThreshold
                    )
                    let item = QuotaAlertItem(
                        agent: snap.agent,
                        accountBadge: badge,
                        groupName: group.name,
                        bucket: bucket
                    )
                    if sev == .critical {
                        critical.append(item)
                        if bucket.isDepleted {
                            depleted.append(item)
                        } else if !dismissedAlertIDs.contains(item.id) {
                            activeBannerCritical.append(item)
                        }
                    } else if sev == .warning {
                        warning.append(item)
                    }
                }
            }

            let shortSev = agentShort.map {
                QuotaSeverity.from(
                    remainingFraction: $0,
                    criticalThreshold: criticalThreshold,
                    warningThreshold: warningThreshold
                )
            } ?? .healthy
            let weeklySev = agentWeekly.map {
                QuotaSeverity.from(
                    remainingFraction: $0,
                    criticalThreshold: criticalThreshold,
                    warningThreshold: warningThreshold
                )
            } ?? .healthy

            agentStats.append(
                AgentMenuBarStat(
                    agent: snap.agent,
                    isActive: agentShort != nil || agentWeekly != nil,
                    shortTermFraction: agentShort,
                    weeklyFraction: agentWeekly,
                    shortTermSeverity: shortSev,
                    weeklySeverity: weeklySev
                )
            )
        }

        let overall: QuotaSeverity
        if !critical.isEmpty {
            overall = .critical
        } else if !warning.isEmpty {
            overall = .warning
        } else {
            overall = .healthy
        }

        return AggregatedQuotaSummary(
            overallSeverity: overall,
            minShortTermFraction: minShort,
            minWeeklyFraction: minWeekly,
            agentStats: agentStats,
            criticalAlerts: critical,
            activeCriticalBannerAlerts: activeBannerCritical,
            depletedAlerts: depleted,
            warningAlerts: warning,
            readyNotifications: unexpiredReady,
            activeAgentCount: activeCount
        )
    }
}
