import Foundation
import Testing
@testable import QuotaMonitorCore

@Suite("Quota Alert Thresholds and Multi-Agent Menu Bar Icon States")
struct QuotaAlertAndIconTests {
    private func makeSnapshot(
        agent: AgentKind,
        accountType: String,
        plan: String,
        shortTerm: Double,
        weekly: Double
    ) -> AgentQuotaSnapshot {
        AgentQuotaSnapshot(
            agent: agent,
            status: .active,
            account: AccountInfo(email: "dev@example.com", accountType: accountType, planBadge: plan),
            groups: [
                QuotaGroup(
                    id: "main",
                    name: "Main",
                    buckets: [
                        QuotaBucket(id: "5h", title: "5h Limit", windowKind: .shortTerm, remainingFraction: shortTerm),
                        QuotaBucket(id: "7d", title: "Weekly Limit", windowKind: .weekly, remainingFraction: weekly)
                    ]
                )
            ]
        )
    }

    @Test("Menu bar omits inactive accounts in both Single Icon and Per-Agent styles")
    func singleIconAndAllAgentsStyles() {
        let snapshots = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 0.45, weekly: 0.84),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 1.0, weekly: 0.99),
            AgentQuotaSnapshot(agent: .claude, status: .inactive(reason: "No active account"))
        ]

        let summary = AggregatedQuotaSummary.compute(from: snapshots)
        #expect(summary.overallSeverity == .healthy)
        #expect(summary.activeAgentCount == 2)
        #expect(summary.agentStats.count == 3)
        #expect(summary.agentStats[2].isActive == false)

        // Single unified icon displays ONLY the 2 active agents (inactive Claude omitted)
        let singleMetrics = MenuBarIconRenderer.describe(summary: summary, style: .singleIcon)
        #expect(singleMetrics.isTemplate == true)
        #expect(singleMetrics.width == 30)
        #expect(singleMetrics.displayedAgentCount == 2)
        #expect(singleMetrics.modeDescription == "single-icon-healthy:2")

        let singleImg = MenuBarIconRenderer.render(summary: summary, style: .singleIcon)
        #expect(singleImg.isTemplate == true)
        #expect(singleImg.size.width == 30)
        #expect(singleImg.size.height == 18)

        // Per-Agent style displays ONLY the 2 active agents (A & C; no empty L slot)
        let allMetrics = MenuBarIconRenderer.describe(summary: summary, style: .allAgents)
        #expect(allMetrics.isTemplate == true)
        #expect(allMetrics.displayedAgentCount == 2)
        #expect(allMetrics.modeDescription == "all-agents-healthy:2")
        #expect(allMetrics.width >= 70 && allMetrics.width < 95)
    }

    @Test("Warning isolates amber severity to the affected agent and timeframe in both styles")
    func warningIsolatesAffectedAgent() {
        let snapshots = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 0.18, weekly: 0.84),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 1.0, weekly: 0.99),
            AgentQuotaSnapshot(agent: .claude, status: .inactive(reason: "No active account"))
        ]

        let summary = AggregatedQuotaSummary.compute(from: snapshots)
        #expect(summary.overallSeverity == .warning)
        #expect(summary.agentStats[0].shortTermSeverity == .warning)
        #expect(summary.agentStats[0].weeklySeverity == .healthy)
        #expect(summary.agentStats[1].overallSeverity == .healthy)
        #expect(summary.agentStats[2].overallSeverity == .healthy)

        let singleWarn = MenuBarIconRenderer.describe(summary: summary, style: .singleIcon)
        #expect(singleWarn.isTemplate == false)
        #expect(singleWarn.modeDescription == "single-icon-warning:2")

        let allWarn = MenuBarIconRenderer.describe(summary: summary, style: .allAgents)
        #expect(allWarn.isTemplate == false)
        #expect(allWarn.modeDescription == "all-agents-warning:2")
    }

    @Test("Quota hitting 10% triggers critical non-template taskbar icon identifying agent and 5h vs Weekly")
    func critical10PercentShortTermAndWeekly() {
        let snap5h = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 0.10, weekly: 0.85),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 0.95, weekly: 0.90)
        ]
        let summary5h = AggregatedQuotaSummary.compute(from: snap5h)
        #expect(summary5h.overallSeverity == .critical)
        #expect(summary5h.primaryCriticalAlert?.agent == .antigravity)
        #expect(summary5h.primaryCriticalAlert?.bucket.windowKind == .shortTerm)
        #expect(MenuBarIconRenderer.criticalLabelText(for: summary5h) == "AGY 5h 10%")

        let snapWeekly = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 0.60, weekly: 0.85),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 0.80, weekly: 0.07)
        ]
        let summaryWeekly = AggregatedQuotaSummary.compute(from: snapWeekly)
        #expect(summaryWeekly.overallSeverity == .critical)
        #expect(summaryWeekly.primaryCriticalAlert?.agent == .codex)
        #expect(summaryWeekly.primaryCriticalAlert?.bucket.windowKind == .weekly)
        #expect(MenuBarIconRenderer.criticalLabelText(for: summaryWeekly) == "CDX 7d 7%")

        for style in MenuBarDisplayStyle.allCases {
            let img = MenuBarIconRenderer.render(summary: summaryWeekly, style: style)
            #expect(img.size.width >= 70)
            #expect(img.size.height == 18)
            #expect(img.isTemplate == false)
        }
    }

    @Test("Inactive Claude account never triggers low-quota alerts")
    func inactiveAgentIgnored() {
        let claudeInactive = AgentQuotaSnapshot(
            agent: .claude,
            status: .inactive(reason: "No active account"),
            groups: [
                QuotaGroup(id: "g", name: "G", buckets: [
                    QuotaBucket(id: "b", title: "5h", windowKind: .shortTerm, remainingFraction: 0.0)
                ])
            ]
        )
        let summary = AggregatedQuotaSummary.compute(from: [claudeInactive])
        #expect(summary.overallSeverity == .healthy)
        #expect(summary.criticalAlerts.isEmpty)
        #expect(summary.activeAgentCount == 0)
        #expect(summary.agentStats.count == 1)
        #expect(summary.agentStats[0].isActive == false)
    }

    @Test("Builds concise multi-line rollover tooltip with per-agent 5h and 7d percentages")
    func menuBarRolloverTooltip() {
        let now = Date()
        let snapshots = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 0.45, weekly: 0.84),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 1.0, weekly: 0.99),
            AgentQuotaSnapshot(agent: .claude, status: .inactive(reason: "No active account"))
        ]
        let summary = AggregatedQuotaSummary.compute(from: snapshots)
        let tooltip = QuotaFormatting.menuBarTooltip(
            snapshots: snapshots,
            summary: summary,
            menuBarDisplayStyle: .singleIcon,
            criticalThresholdPercent: 10,
            lastUpdated: now,
            now: now
        )

        #expect(tooltip.contains("CodeAgents Quota Monitor · Healthy"))
        #expect(tooltip.contains("Bars: Top 5h · Bottom 7d (AGY | CDX)"))
        #expect(tooltip.contains("Antigravity (Google AI): 5h 45% · 7d 84%"))
        #expect(tooltip.contains("Codex (Plus): 5h 100% · 7d 99%"))
        #expect(tooltip.contains("Claude Code: No active account"))
        #expect(tooltip.contains("Updated just now"))

        let perAgentTooltip = QuotaFormatting.menuBarTooltip(
            snapshots: snapshots,
            summary: summary,
            menuBarDisplayStyle: .allAgents,
            criticalThresholdPercent: 10,
            lastUpdated: now,
            now: now
        )
        #expect(perAgentTooltip.contains("Layout: Top 5h · Bottom 7d (AGY | CDX)"))
    }

    @Test("Reset countdown stays mathematically consistent with wall-clock time as clock advances")
    func resetCountdownConsistency() {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = 20
        comps.hour = 19
        comps.minute = 32
        comps.second = 0
        let calendar = Calendar.current
        let now1932 = calendar.date(from: comps)!
        let reset2142 = now1932.addingTimeInterval((2 * 60 + 10) * 60) // 21:42 (2h 10m later)

        let textAt1932 = QuotaFormatting.resetDescription(
            for: reset2142,
            windowKind: .shortTerm,
            now: now1932
        )
        #expect(textAt1932 == "in 2h 10m · 21:42")

        // Advance current clock by 1 hour to 20:32 -> countdown must decrease by 1 hour
        let now2032 = now1932.addingTimeInterval(3600)
        let textAt2032 = QuotaFormatting.resetDescription(
            for: reset2142,
            windowKind: .shortTerm,
            now: now2032
        )
        #expect(textAt2032 == "in 1h 10m · 21:42")
    }

    @Test("Depleted 0% bucket returns menu bar to live multi-agent bars instead of sticking on red capsule")
    func depletedZeroReturnsToLiveBars() {
        let now = Date()
        let snapshots = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 0.70, weekly: 0.37),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 0.0, weekly: 0.84)
        ]

        let summary = AggregatedQuotaSummary.compute(from: snapshots)
        #expect(summary.overallSeverity == .critical)
        #expect(summary.menuBarPresentation == .bars)
        #expect(summary.activeCriticalBannerAlerts.isEmpty)
        #expect(summary.depletedAlerts.count == 1)
        #expect(summary.depletedAlerts.first?.agent == .codex)
        #expect(summary.agentStats[1].shortTermDepleted == true)
        #expect(summary.agentStats[1].weeklyDepleted == false)

        let singleMetrics = MenuBarIconRenderer.describe(summary: summary, style: .singleIcon)
        #expect(singleMetrics.displayedAgentCount == 2)
        #expect(singleMetrics.isTemplate == false)
        #expect(singleMetrics.modeDescription == "single-icon-depleted-bars:2")

        let allMetrics = MenuBarIconRenderer.describe(summary: summary, style: .allAgents)
        #expect(allMetrics.displayedAgentCount == 2)
        #expect(allMetrics.isTemplate == false)
        #expect(allMetrics.modeDescription == "all-agents-depleted-bars:2")

        let tooltip = QuotaFormatting.menuBarTooltip(snapshots: snapshots, summary: summary, lastUpdated: now, now: now)
        #expect(tooltip.contains("Depleted (0%)"))
        #expect(tooltip.contains("Antigravity (Google AI): 5h 70% · 7d 37%"))
        #expect(tooltip.contains("Codex (Plus): 5h 0% · 7d 84%"))
    }

    @Test("Dismissing an active critical alert returns menu bar immediately to live multi-agent bars")
    func dismissingCriticalAlertReturnsToBars() {
        let snapshots = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 0.70, weekly: 0.37),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 0.07, weekly: 0.84)
        ]

        let beforeDismiss = AggregatedQuotaSummary.compute(from: snapshots)
        #expect(beforeDismiss.menuBarPresentation == .criticalCapsule)
        let alertID = try! #require(beforeDismiss.activeCriticalBannerAlerts.first?.id)

        let afterDismiss = AggregatedQuotaSummary.compute(from: snapshots, dismissedAlertIDs: [alertID])
        #expect(afterDismiss.menuBarPresentation == .bars)
        #expect(afterDismiss.activeCriticalBannerAlerts.isEmpty)
        #expect(MenuBarIconRenderer.describe(summary: afterDismiss, style: .singleIcon).displayedAgentCount == 2)
    }

    @Test("Ready notification displays emerald green Ready capsule in menu bar and tooltip")
    func readyNotificationCapsule() {
        let now = Date()
        let snapshots = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 0.70, weekly: 0.37),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 1.0, weekly: 0.84)
        ]
        let ready = QuotaReadyItem(
            id: QuotaAlertItem.makeID(agent: .codex, groupName: "Main", bucketID: "5h"),
            agent: .codex,
            accountBadge: "Plus",
            groupName: "Main",
            windowKind: .shortTerm,
            remainingFraction: 1.0,
            readyAt: now
        )

        let summary = AggregatedQuotaSummary.compute(from: snapshots, readyNotifications: [ready])
        #expect(summary.menuBarPresentation == .readyCapsule)
        #expect(MenuBarIconRenderer.readyLabelText(for: summary) == "CDX 5h Ready")

        let metrics = MenuBarIconRenderer.describe(summary: summary, style: .singleIcon)
        #expect(metrics.isTemplate == false)
        #expect(metrics.modeDescription == "ready-alert:CDX 5h Ready")

        let img = MenuBarIconRenderer.render(summary: summary, style: .allAgents)
        #expect(img.isTemplate == false)
        #expect(img.size.width >= 80)
        #expect(img.size.height == 18)

        let tooltip = QuotaFormatting.menuBarTooltip(snapshots: snapshots, summary: summary, lastUpdated: now, now: now)
        #expect(tooltip.contains("✓ Quota Ready Again"))
        #expect(tooltip.contains("Ready: Codex (Plus) 5h · 100%"))
    }

    @Test("Ready capsule returns immediately to normal icon after one click and auto-expires after 15 minutes")
    func readyNotificationClickOnceAnd15MinExpiry() {
        let baseTime = Date(timeIntervalSince1970: 1_766_270_000)
        let snapshots = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 0.70, weekly: 0.37),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 1.0, weekly: 0.84)
        ]
        let ready = QuotaReadyItem(
            id: QuotaAlertItem.makeID(agent: .codex, groupName: "Main", bucketID: "5h"),
            agent: .codex,
            accountBadge: "Plus",
            groupName: "Main",
            windowKind: .shortTerm,
            remainingFraction: 1.0,
            readyAt: baseTime
        )

        // 1. At 14m 59s (unclicked): green Ready capsule is still active
        let almostExpired = AggregatedQuotaSummary.compute(
            from: snapshots,
            readyNotifications: [ready],
            now: baseTime.addingTimeInterval(14 * 60 + 59)
        )
        #expect(almostExpired.menuBarPresentation == .readyCapsule)
        #expect(almostExpired.readyNotifications.count == 1)

        // 2. Clicking once marks menuBarAcknowledged -> menu bar returns immediately to normal bars,
        //    while the opened popover can still display the Ready banner for that visit
        let afterClick = AggregatedQuotaSummary.compute(
            from: snapshots,
            readyNotifications: [ready.acknowledgingMenuBar()],
            now: baseTime.addingTimeInterval(30)
        )
        #expect(afterClick.menuBarPresentation == .bars)
        #expect(afterClick.readyNotifications.count == 1)
        #expect(MenuBarIconRenderer.describe(summary: afterClick, style: .singleIcon).modeDescription == "single-icon-healthy:2")

        // 3. At 15m 00s (never clicked): auto-expires completely back to normal icon & no banner
        let expired = AggregatedQuotaSummary.compute(
            from: snapshots,
            readyNotifications: [ready],
            now: baseTime.addingTimeInterval(15 * 60)
        )
        #expect(expired.menuBarPresentation == .bars)
        #expect(expired.readyNotifications.isEmpty)
        #expect(MenuBarIconRenderer.describe(summary: expired, style: .singleIcon).isTemplate == true)
    }

    @Test("Formats footer status with updated-ago and next update wall-clock time")
    func updatedStatusWithNextUpdate() {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = 24
        comps.hour = 19
        comps.minute = 10
        comps.second = 0
        let now = Calendar.current.date(from: comps)!
        let twoMinsAgo = now.addingTimeInterval(-120)
        let inOneMin = now.addingTimeInterval(60)

        let combined = QuotaFormatting.updatedStatusString(
            lastUpdated: twoMinsAgo,
            nextUpdate: inOneMin,
            now: now
        )
        #expect(combined == "Updated 2m ago · next update at: 19:11")

        let withoutNext = QuotaFormatting.updatedStatusString(
            lastUpdated: twoMinsAgo,
            nextUpdate: nil,
            now: now
        )
        #expect(withoutNext == "Updated 2m ago")
    }

    @Test("Detects surprise early full resets before scheduled expiration and renders sparkle capsule")
    func surpriseEarlyResetDetectionAndCapsule() {
        let now = Date(timeIntervalSince1970: 1_766_900_000)
        let twoHoursLater = now.addingTimeInterval(2 * 3600)
        let fiveMinsLater = now.addingTimeInterval(5 * 60)
        let fiveMinsAgo = now.addingTimeInterval(-5 * 60)

        // 1. Mid-day jump 34% -> 100% with 2h remaining before expiration => surprise early reset!
        let prevLow = QuotaBucketObservation(remainingFraction: 0.34, resetAt: twoHoursLater)
        #expect(EarlyResetDetector.isSurpriseEarlyReset(previous: prevLow, currentRemainingFraction: 1.0, now: now) == true)

        // 2. Small fluctuation 78% -> 82% => NOT a full reset
        let prevMid = QuotaBucketObservation(remainingFraction: 0.78, resetAt: twoHoursLater)
        #expect(EarlyResetDetector.isSurpriseEarlyReset(previous: prevMid, currentRemainingFraction: 0.82, now: now) == false)

        // 3. Normal reset near or after expiration => NOT a surprise early reset
        let prevDueSoon = QuotaBucketObservation(remainingFraction: 0.34, resetAt: fiveMinsLater)
        #expect(EarlyResetDetector.isSurpriseEarlyReset(previous: prevDueSoon, currentRemainingFraction: 1.0, now: now) == false)
        let prevExpired = QuotaBucketObservation(remainingFraction: 0.34, resetAt: fiveMinsAgo)
        #expect(EarlyResetDetector.isSurpriseEarlyReset(previous: prevExpired, currentRemainingFraction: 1.0, now: now) == false)

        // 4. Menu bar capsule & tooltip format
        let snapshots = [
            makeSnapshot(agent: .antigravity, accountType: "Google OAuth", plan: "Google AI", shortTerm: 1.0, weekly: 0.90),
            makeSnapshot(agent: .codex, accountType: "ChatGPT", plan: "Plus", shortTerm: 1.0, weekly: 0.84)
        ]
        let early = QuotaReadyItem(
            id: QuotaAlertItem.makeID(agent: .codex, groupName: "Main", bucketID: "5h"),
            agent: .codex,
            accountBadge: "Plus",
            groupName: "Main",
            windowKind: .shortTerm,
            remainingFraction: 1.0,
            readyAt: now,
            isEarlyReset: true,
            previousFraction: 0.34
        )
        let summary = AggregatedQuotaSummary.compute(from: snapshots, readyNotifications: [early], now: now)
        #expect(summary.menuBarPresentation == .readyCapsule)
        #expect(MenuBarIconRenderer.readyLabelText(for: summary) == "CDX 5h Reset!")

        let img = MenuBarIconRenderer.render(summary: summary, style: .allAgents)
        #expect(img.isTemplate == false)
        #expect(img.size.height == 18)

        let tooltip = QuotaFormatting.menuBarTooltip(snapshots: snapshots, summary: summary, lastUpdated: now, now: now)
        #expect(tooltip.contains("✦ Surprise Quota Reset!"))
        #expect(tooltip.contains("Early reset: Codex (Plus) 5h · 34% → 100%"))
    }
}
