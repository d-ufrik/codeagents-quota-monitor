import AppKit
import Foundation
import Observation
import QuotaMonitorCore

public enum PreviewAlertSimulation: String, CaseIterable, Identifiable, Sendable {
    case off = "Live Data"
    case lowShortTerm = "Test 5h ≤10%"
    case lowWeekly = "Test Weekly ≤10%"

    public var id: String { rawValue }
}

@MainActor
@Observable
public final class QuotaStore {
    public var liveSnapshots: [AgentQuotaSnapshot] = []
    public var isRefreshing: Bool = false
    public var lastUpdated: Date?
    public var simulationMode: PreviewAlertSimulation = .off

    public var refreshIntervalSeconds: Int {
        didSet {
            UserDefaults.standard.set(refreshIntervalSeconds, forKey: "CodeAgentsQuotaMonitor.refreshIntervalSeconds")
            restartTimer()
        }
    }

    public var showInactiveAgents: Bool {
        didSet {
            UserDefaults.standard.set(showInactiveAgents, forKey: "CodeAgentsQuotaMonitor.showInactiveAgents")
        }
    }

    public var criticalThresholdPercent: Int {
        didSet {
            UserDefaults.standard.set(criticalThresholdPercent, forKey: "CodeAgentsQuotaMonitor.criticalThresholdPercent")
        }
    }

    public var menuBarDisplayStyle: MenuBarDisplayStyle {
        didSet {
            UserDefaults.standard.set(menuBarDisplayStyle.rawValue, forKey: "CodeAgentsQuotaMonitor.menuBarDisplayStyle")
        }
    }

    private let aggregator: QuotaAggregator
    private var refreshTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?

    public init(aggregator: QuotaAggregator = QuotaAggregator(), startPolling: Bool = true) {
        self.aggregator = aggregator
        let savedInterval = UserDefaults.standard.integer(forKey: "CodeAgentsQuotaMonitor.refreshIntervalSeconds")
        self.refreshIntervalSeconds = savedInterval > 0 ? savedInterval : 180

        self.showInactiveAgents = UserDefaults.standard.bool(forKey: "CodeAgentsQuotaMonitor.showInactiveAgents")

        let savedThreshold = UserDefaults.standard.integer(forKey: "CodeAgentsQuotaMonitor.criticalThresholdPercent")
        self.criticalThresholdPercent = savedThreshold > 0 ? savedThreshold : 10

        if let rawStyle = UserDefaults.standard.string(forKey: "CodeAgentsQuotaMonitor.menuBarDisplayStyle") {
            if let parsed = MenuBarDisplayStyle(rawValue: rawStyle) {
                self.menuBarDisplayStyle = parsed
            } else if rawStyle == "All Agents (3)" || rawStyle == "Per-Agent" {
                self.menuBarDisplayStyle = .allAgents
            } else {
                self.menuBarDisplayStyle = .singleIcon
            }
        } else {
            self.menuBarDisplayStyle = .singleIcon
        }

        if startPolling {
            setupWakeObserver()
            restartTimer()
            Task { [weak self] in
                await self?.refresh()
            }
        }
    }

    public var criticalThresholdFraction: Double {
        Double(criticalThresholdPercent) / 100.0
    }

    public var displayedSnapshots: [AgentQuotaSnapshot] {
        let base = liveSnapshots
        switch simulationMode {
        case .off:
            return base
        case .lowShortTerm:
            return applySimulatedLowQuota(to: base, targetWindow: .shortTerm, remaining: 0.08)
        case .lowWeekly:
            return applySimulatedLowQuota(to: base, targetWindow: .weekly, remaining: 0.07)
        }
    }

    public var visibleSnapshots: [AgentQuotaSnapshot] {
        displayedSnapshots.filter { snap in
            showInactiveAgents || snap.status.isActive || isError(snap.status)
        }
    }

    public var summary: AggregatedQuotaSummary {
        AggregatedQuotaSummary.compute(
            from: displayedSnapshots,
            criticalThreshold: criticalThresholdFraction
        )
    }

    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let fetched = await aggregator.fetchAll()
        liveSnapshots = fetched
        lastUpdated = Date()
    }

    private func isError(_ status: AgentStatus) -> Bool {
        if case .error = status { return true }
        return false
    }

    private func restartTimer() {
        refreshTask?.cancel()
        let interval = max(30, refreshIntervalSeconds)
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { break }
                await self?.refresh()
            }
        }
    }

    private func setupWakeObserver() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refresh()
            }
        }
    }

    private func applySimulatedLowQuota(
        to snapshots: [AgentQuotaSnapshot],
        targetWindow: QuotaWindowKind,
        remaining: Double
    ) -> [AgentQuotaSnapshot] {
        var didMutate = false
        return snapshots.map { snap in
            guard snap.status.isActive, !didMutate else { return snap }
            let targetAgent: AgentKind = (targetWindow == .shortTerm) ? .antigravity : .codex
            guard snap.agent == targetAgent || snapshots.filter(\.status.isActive).count == 1 else {
                return snap
            }
            let updatedGroups = snap.groups.map { group -> QuotaGroup in
                let updatedBuckets = group.buckets.map { bucket -> QuotaBucket in
                    if !didMutate && bucket.windowKind == targetWindow {
                        didMutate = true
                        return QuotaBucket(
                            id: bucket.id,
                            title: bucket.title,
                            windowKind: bucket.windowKind,
                            windowDurationMinutes: bucket.windowDurationMinutes,
                            remainingFraction: remaining,
                            resetAt: bucket.resetAt ?? Date().addingTimeInterval(targetWindow == .shortTerm ? 2400 : 172800),
                            statusText: bucket.statusText
                        )
                    }
                    return bucket
                }
                return QuotaGroup(id: group.id, name: group.name, subtitle: group.subtitle, buckets: updatedBuckets)
            }
            return AgentQuotaSnapshot(
                agent: snap.agent,
                status: snap.status,
                account: snap.account,
                groups: updatedGroups,
                bonusBadge: snap.bonusBadge,
                fetchedAt: snap.fetchedAt
            )
        }
    }
}
