import AppKit
import Foundation
import Observation
import QuotaMonitorCore

public enum PreviewAlertSimulation: String, CaseIterable, Identifiable, Sendable {
    case off = "Live"
    case lowShortTerm = "≤10%"
    case depletedZero = "0%"
    case readyAgain = "Ready"

    public var id: String { rawValue }
}

public enum UpdateUIState: Equatable, Sendable {
    case idle
    case checking
    case upToDate(SemanticVersion)
    case available(UpdateReleaseInfo)
    case installing(String)
    case failed(String)
}

@MainActor
@Observable
public final class QuotaStore {
    public var liveSnapshots: [AgentQuotaSnapshot] = []
    public var isRefreshing: Bool = false
    public var lastUpdated: Date?
    public var nextUpdateAt: Date?
    public var simulationMode: PreviewAlertSimulation = .off
    public var updateState: UpdateUIState = .idle
    public var localAPIState: LocalAPIState = .stopped
    public var skillStatus: SkillInstallStatus = .notInstalled
    public var skillActionMessage: String?

    /// Used by headless preview rendering to show the one-time skill install prompt.
    public var forceShowSkillPromptForPreview: Bool = false

    /// Critical (1%–10%) alert IDs dismissed by the user until the bucket recovers.
    public var dismissedAlertIDs: Set<String> = []

    /// Depleted (0%) top-strip alert IDs hidden by the user until the bucket recovers.
    public var dismissedDepletedBannerIDs: Set<String> = []

    /// Bucket IDs the user wants a green "Ready" menu bar notification for once reset.
    public var watchedForReadyIDs: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(watchedForReadyIDs).sorted(), forKey: "CodeAgentsQuotaMonitor.watchedForReadyIDs")
        }
    }

    /// Watched buckets that have reset and are waiting for the user to acknowledge.
    public var readyNotifications: [QuotaReadyItem] = []

    /// Buckets explicitly unwatched by the user during the current depletion cycle so auto-watch doesn't re-add them.
    private var manuallyUnwatchedIDs: Set<String> = []

    /// Bucket IDs known to be low or depleted on the most recent live poll.
    private var previouslyLowOrDepletedIDs: Set<String> = []

    /// Last observed fraction & reset timestamp per bucket for surprise early-reset detection.
    private var previousBucketObservations: [String: QuotaBucketObservation] = [:]

    public let currentVersion: SemanticVersion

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

    public var autoNotifyWhenReady: Bool {
        didSet {
            UserDefaults.standard.set(autoNotifyWhenReady, forKey: "CodeAgentsQuotaMonitor.autoNotifyWhenReady")
        }
    }

    public var notifyOnEarlyResets: Bool {
        didSet {
            UserDefaults.standard.set(notifyOnEarlyResets, forKey: "CodeAgentsQuotaMonitor.notifyOnEarlyResets")
        }
    }

    public var automaticallyCheckForUpdates: Bool {
        didSet {
            UserDefaults.standard.set(automaticallyCheckForUpdates, forKey: "CodeAgentsQuotaMonitor.automaticallyCheckForUpdates")
            restartUpdateTimer()
        }
    }

    public var localAPIEnabled: Bool {
        didSet {
            UserDefaults.standard.set(localAPIEnabled, forKey: "CodeAgentsQuotaMonitor.localAPIEnabled")
            syncLocalAPIServerState()
        }
    }

    public var localAPIPort: Int {
        didSet {
            UserDefaults.standard.set(localAPIPort, forKey: "CodeAgentsQuotaMonitor.localAPIPort")
        }
    }

    public var hasDismissedSkillPrompt: Bool {
        didSet {
            UserDefaults.standard.set(hasDismissedSkillPrompt, forKey: "CodeAgentsQuotaMonitor.hasDismissedSkillPrompt")
        }
    }

    private let aggregator: QuotaAggregator
    private let updateService: GitHubUpdateService
    private let apiServer: LocalQuotaAPIServer
    private let skillInstaller: AgentSkillInstaller
    private var refreshTask: Task<Void, Never>?
    private var fastRetryTask: Task<Void, Never>?
    private var updateTimerTask: Task<Void, Never>?
    private var readyExpiryTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?
    private var consecutiveErrorCounts: [AgentKind: Int] = [:]

    public init(
        aggregator: QuotaAggregator = QuotaAggregator(),
        updateService: GitHubUpdateService = GitHubUpdateService(),
        skillInstaller: AgentSkillInstaller = AgentSkillInstaller(),
        currentVersion: SemanticVersion = GitHubUpdateService.currentInstalledVersion,
        startPolling: Bool = true
    ) {
        self.aggregator = aggregator
        self.updateService = updateService
        self.skillInstaller = skillInstaller
        self.apiServer = LocalQuotaAPIServer(
            version: currentVersion.description,
            cacheFileURL: skillInstaller.cacheFileURL
        )
        self.currentVersion = currentVersion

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

        if UserDefaults.standard.object(forKey: "CodeAgentsQuotaMonitor.autoNotifyWhenReady") != nil {
            self.autoNotifyWhenReady = UserDefaults.standard.bool(forKey: "CodeAgentsQuotaMonitor.autoNotifyWhenReady")
        } else {
            self.autoNotifyWhenReady = true
        }

        if UserDefaults.standard.object(forKey: "CodeAgentsQuotaMonitor.notifyOnEarlyResets") != nil {
            self.notifyOnEarlyResets = UserDefaults.standard.bool(forKey: "CodeAgentsQuotaMonitor.notifyOnEarlyResets")
        } else {
            self.notifyOnEarlyResets = true
        }

        if let savedWatched = UserDefaults.standard.stringArray(forKey: "CodeAgentsQuotaMonitor.watchedForReadyIDs") {
            self.watchedForReadyIDs = Set(savedWatched)
        } else {
            self.watchedForReadyIDs = []
        }

        if UserDefaults.standard.object(forKey: "CodeAgentsQuotaMonitor.automaticallyCheckForUpdates") != nil {
            self.automaticallyCheckForUpdates = UserDefaults.standard.bool(forKey: "CodeAgentsQuotaMonitor.automaticallyCheckForUpdates")
        } else {
            self.automaticallyCheckForUpdates = true
        }

        if UserDefaults.standard.object(forKey: "CodeAgentsQuotaMonitor.localAPIEnabled") != nil {
            self.localAPIEnabled = UserDefaults.standard.bool(forKey: "CodeAgentsQuotaMonitor.localAPIEnabled")
        } else {
            self.localAPIEnabled = true
        }

        let savedPort = UserDefaults.standard.integer(forKey: "CodeAgentsQuotaMonitor.localAPIPort")
        self.localAPIPort = (1024...65535).contains(savedPort) ? savedPort : LocalQuotaAPIServer.defaultPort

        self.hasDismissedSkillPrompt = UserDefaults.standard.bool(forKey: "CodeAgentsQuotaMonitor.hasDismissedSkillPrompt")

        self.apiServer.onStateChange = { [weak self] newState in
            Task { @MainActor [weak self] in
                self?.localAPIState = newState
            }
        }

        self.skillStatus = skillInstaller.status(expectedPort: localAPIPort)

        if startPolling {
            syncLocalAPIServerState()
            setupWakeObserver()
            restartTimer()
            restartUpdateTimer()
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
        case .off, .readyAgain:
            return base
        case .lowShortTerm:
            return applySimulatedQuota(to: base, preferredAgent: .antigravity, targetWindow: .shortTerm, remaining: 0.08)
        case .depletedZero:
            return applySimulatedQuota(to: base, preferredAgent: .codex, targetWindow: .shortTerm, remaining: 0.0)
        }
    }

    /// Shows active agents, error states, and agents whose companion desktop app is installed
    /// (e.g., Antigravity.app or ChatGPT.app) even when `showInactiveAgents` is off.
    public var visibleSnapshots: [AgentQuotaSnapshot] {
        displayedSnapshots.filter { snap in
            showInactiveAgents
                || snap.status.isActive
                || snap.status.isCLIMissingWithDesktopApp
                || isError(snap.status)
        }
    }

    private var effectiveReadyNotifications: [QuotaReadyItem] {
        if simulationMode == .readyAgain {
            let target = liveSnapshots.first(where: { $0.agent == .codex && $0.status.isActive })
                ?? liveSnapshots.first(where: { $0.status.isActive })
            let agent = target?.agent ?? .codex
            let badge = target?.account?.planBadge ?? target?.account?.accountType ?? "Plus"
            let groupName = target?.groups.first?.name ?? "Codex Usage"
            let bucketID = target?.groups.first?.buckets.first(where: { $0.windowKind == .shortTerm })?.id ?? "codex-primary"
            return [
                QuotaReadyItem(
                    id: QuotaAlertItem.makeID(agent: agent, groupName: groupName, bucketID: bucketID),
                    agent: agent,
                    accountBadge: badge,
                    groupName: groupName,
                    windowKind: .shortTerm,
                    remainingFraction: 1.0,
                    readyAt: Date()
                )
            ]
        }
        return readyNotifications
    }

    public var summary: AggregatedQuotaSummary {
        AggregatedQuotaSummary.compute(
            from: displayedSnapshots,
            criticalThreshold: criticalThresholdFraction,
            dismissedAlertIDs: simulationMode == .off ? dismissedAlertIDs : [],
            readyNotifications: effectiveReadyNotifications
        )
    }

    /// Depleted (`0%`) alerts that haven't been hidden from the compact top strip.
    public var visibleDepletedBannerAlerts: [QuotaAlertItem] {
        let hidden = simulationMode == .off ? dismissedDepletedBannerIDs : []
        return summary.depletedAlerts.filter { !hidden.contains($0.id) }
    }

    public func isWatchingForReady(alertID: String) -> Bool {
        if simulationMode == .depletedZero && autoNotifyWhenReady && !manuallyUnwatchedIDs.contains(alertID) {
            return true
        }
        return watchedForReadyIDs.contains(alertID)
    }

    public func toggleWatchForReady(alertID: String) {
        if isWatchingForReady(alertID: alertID) {
            watchedForReadyIDs.remove(alertID)
            manuallyUnwatchedIDs.insert(alertID)
        } else {
            watchedForReadyIDs.insert(alertID)
            manuallyUnwatchedIDs.remove(alertID)
        }
    }

    public func dismissAlert(id: String) {
        if simulationMode != .off {
            simulationMode = .off
            return
        }
        dismissedAlertIDs.insert(id)
    }

    public func dismissAllActiveCriticalAlerts() {
        if simulationMode != .off {
            simulationMode = .off
            return
        }
        for alert in summary.activeCriticalBannerAlerts {
            dismissedAlertIDs.insert(alert.id)
        }
    }

    public func dismissDepletedBanner(id: String) {
        if simulationMode != .off {
            simulationMode = .off
            return
        }
        dismissedDepletedBannerIDs.insert(id)
    }

    /// Called the instant the user clicks the menu bar icon once:
    /// immediately restores the normal live bars icon while letting the opened popover show the Ready banner once.
    public func acknowledgeReadyCapsuleOnClick() {
        guard simulationMode == .off, !readyNotifications.isEmpty else { return }
        let updated = readyNotifications.map { $0.acknowledgingMenuBar() }
        if updated != readyNotifications {
            readyNotifications = updated
        }
    }

    /// Called when the popover closes so one-shot acknowledged Ready banners don't linger on future opens.
    public func clearAcknowledgedReadyNotifications() {
        guard simulationMode == .off else { return }
        if readyNotifications.contains(where: \.menuBarAcknowledged) {
            readyNotifications.removeAll(where: \.menuBarAcknowledged)
            scheduleReadyNotificationExpiry()
        }
    }

    /// Removes any Ready notifications older than 15 minutes so the green capsule never lingers indefinitely.
    public func pruneExpiredReadyNotifications(now: Date = Date()) {
        guard !readyNotifications.isEmpty else { return }
        let before = readyNotifications.count
        readyNotifications.removeAll { $0.isExpired(at: now) }
        if readyNotifications.count != before {
            scheduleReadyNotificationExpiry(now: now)
        }
    }

    public func dismissReadyNotification(id: String) {
        if simulationMode == .readyAgain {
            simulationMode = .off
            return
        }
        readyNotifications.removeAll { $0.id == id }
        scheduleReadyNotificationExpiry()
    }

    public func dismissAllReadyNotifications() {
        if simulationMode == .readyAgain {
            simulationMode = .off
            return
        }
        readyNotifications.removeAll()
        scheduleReadyNotificationExpiry()
    }

    private func scheduleReadyNotificationExpiry(now: Date = Date()) {
        readyExpiryTask?.cancel()
        readyExpiryTask = nil

        guard let earliestExpiry = readyNotifications
            .map({ $0.readyAt.addingTimeInterval(QuotaReadyItem.defaultLifetime) })
            .min()
        else { return }

        let delay = max(1.0, earliestExpiry.timeIntervalSince(now))
        readyExpiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.pruneExpiredReadyNotifications()
        }
    }

    public var shouldShowOneTimeSkillPrompt: Bool {
        if forceShowSkillPromptForPreview { return true }
        return !hasDismissedSkillPrompt && !skillStatus.isInstalled
    }

    public func refreshSkillStatus() {
        skillStatus = skillInstaller.status(expectedPort: localAPIPort)
    }

    public func dismissOneTimeSkillPrompt() {
        hasDismissedSkillPrompt = true
        forceShowSkillPromptForPreview = false
    }

    public func installOrRepairSkill() {
        do {
            try skillInstaller.installOrUpdate(port: localAPIPort)
            apiServer.setCacheFileURL(skillInstaller.cacheFileURL)
            apiServer.updateSnapshot(
                snapshots: liveSnapshots,
                lastUpdated: lastUpdated,
                nextUpdateAt: nextUpdateAt
            )
            skillStatus = skillInstaller.status(expectedPort: localAPIPort)
            skillActionMessage = "Installed at ~/.agents/skills/agent-quotas (port \(localAPIPort))"
            hasDismissedSkillPrompt = true
            forceShowSkillPromptForPreview = false
        } catch {
            skillActionMessage = "Install failed: \(error.localizedDescription)"
        }
    }

    @discardableResult
    public func applyLocalAPIPort(_ newPort: Int) -> Bool {
        guard (1024...65535).contains(newPort) else {
            skillActionMessage = "Port must be between 1024 and 65535."
            return false
        }
        localAPIPort = newPort
        syncLocalAPIServerState()

        do {
            let updatedConfig = try skillInstaller.updatePortConfig(port: newPort)
            refreshSkillStatus()
            if updatedConfig {
                skillActionMessage = "Updated port to \(newPort) and synced skill config.env."
            } else {
                skillActionMessage = "Port updated to \(newPort)."
            }
        } catch {
            skillActionMessage = "Port set to \(newPort), but skill config update failed: \(error.localizedDescription)"
        }
        return true
    }

    private func syncLocalAPIServerState() {
        apiServer.updateSnapshot(
            snapshots: liveSnapshots,
            lastUpdated: lastUpdated,
            nextUpdateAt: nextUpdateAt
        )
        if localAPIEnabled {
            apiServer.start(port: localAPIPort)
        } else {
            apiServer.stop()
        }
    }

    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        fastRetryTask?.cancel()
        fastRetryTask = nil

        let fetched = await aggregator.fetchAll()
        let reconciled = QuotaRefreshReconciler.reconcile(
            previous: liveSnapshots,
            fetched: fetched,
            errorCounts: consecutiveErrorCounts
        )
        consecutiveErrorCounts = reconciled.errorCounts
        let now = Date()
        reconcileAlertAndReadyState(with: reconciled.snapshots, now: now)
        liveSnapshots = reconciled.snapshots
        lastUpdated = now

        if reconciled.needsFastRetry {
            scheduleFastRetry(from: now)
        } else if nextUpdateAt == nil || (nextUpdateAt ?? now) <= now {
            nextUpdateAt = now.addingTimeInterval(TimeInterval(max(30, refreshIntervalSeconds)))
        }

        apiServer.updateSnapshot(
            snapshots: liveSnapshots,
            lastUpdated: lastUpdated,
            nextUpdateAt: nextUpdateAt
        )
    }

    private func scheduleFastRetry(from now: Date = Date()) {
        fastRetryTask?.cancel()
        nextUpdateAt = now.addingTimeInterval(15)
        fastRetryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    /// Tracks transitions between low/depleted (`≤ threshold` / `0%`) and recovered (`> threshold + 5%`)
    /// so watched buckets trigger a green "Ready" notification, stale dismissals reset automatically,
    /// and unscheduled mid-day full resets trigger a "Surprise Quota Reset!" notification.
    public func reconcileAlertAndReadyState(with snapshots: [AgentQuotaSnapshot], now: Date = Date()) {
        pruneExpiredReadyNotifications(now: now)
        let recoveryThreshold = min(0.95, criticalThresholdFraction + 0.05)
        var currentLowOrDepletedIDs: Set<String> = []
        var nextObservations: [String: QuotaBucketObservation] = previousBucketObservations

        for snap in snapshots where snap.status.isActive {
            let badge = snap.account?.planBadge ?? snap.account?.accountType ?? snap.agent.displayName
            for group in snap.groups {
                for bucket in group.buckets {
                    let alertID = QuotaAlertItem.makeID(agent: snap.agent, groupName: group.name, bucketID: bucket.id)
                    let sev = bucket.severity(criticalThreshold: criticalThresholdFraction)
                    let previousObs = previousBucketObservations[alertID]

                    let detectedEarlyReset: Bool
                    if notifyOnEarlyResets, let previousObs {
                        detectedEarlyReset = EarlyResetDetector.isSurpriseEarlyReset(
                            previous: previousObs,
                            currentRemainingFraction: bucket.remainingFraction,
                            now: now
                        )
                    } else {
                        detectedEarlyReset = false
                    }

                    if sev == .critical {
                        currentLowOrDepletedIDs.insert(alertID)
                        // If a previously ready bucket dipped back to critical, drop stale ready notice
                        readyNotifications.removeAll { $0.id == alertID }
                        // Auto-watch depleted (0%) buckets when enabled (unless user opted out for this cycle)
                        if bucket.isDepleted && autoNotifyWhenReady && !manuallyUnwatchedIDs.contains(alertID) {
                            watchedForReadyIDs.insert(alertID)
                        }
                    } else if bucket.remainingFraction > recoveryThreshold || detectedEarlyReset {
                        // Bucket has recovered: reset dismissals & opt-outs for next cycle
                        dismissedAlertIDs.remove(alertID)
                        dismissedDepletedBannerIDs.remove(alertID)
                        manuallyUnwatchedIDs.remove(alertID)

                        let wasWatched = watchedForReadyIDs.remove(alertID) != nil
                        if wasWatched || detectedEarlyReset {
                            let readyItem = QuotaReadyItem(
                                id: alertID,
                                agent: snap.agent,
                                accountBadge: badge,
                                groupName: group.name,
                                windowKind: bucket.windowKind,
                                remainingFraction: bucket.remainingFraction,
                                readyAt: now,
                                isEarlyReset: detectedEarlyReset,
                                previousFraction: previousObs?.remainingFraction
                            )
                            readyNotifications.removeAll { $0.id == alertID }
                            readyNotifications.append(readyItem)
                        }
                    }

                    nextObservations[alertID] = QuotaBucketObservation(
                        remainingFraction: bucket.remainingFraction,
                        resetAt: bucket.resetAt
                    )
                }
            }
        }

        previouslyLowOrDepletedIDs = currentLowOrDepletedIDs
        previousBucketObservations = nextObservations
        scheduleReadyNotificationExpiry(now: now)
    }

    public func checkForUpdates(userInitiated: Bool) async {
        if case .installing = updateState { return }
        if case .checking = updateState { return }

        if userInitiated {
            updateState = .checking
        }

        do {
            let outcome = try await updateService.checkForUpdates(currentVersion: currentVersion)
            switch outcome {
            case .upToDate(let current):
                if userInitiated {
                    updateState = .upToDate(current)
                } else {
                    updateState = .idle
                }
            case .updateAvailable(let release):
                updateState = .available(release)
            }
        } catch {
            if userInitiated {
                updateState = .failed(error.localizedDescription)
            }
        }
    }

    public func installAvailableUpdate() async {
        guard case .available(let release) = updateState else { return }
        updateState = .installing("Preparing update…")

        do {
            try await updateService.downloadVerifyAndStageInstall(release: release) { [weak self] stage in
                Task { @MainActor [weak self] in
                    self?.updateState = .installing(stage)
                }
            }
            // Detached swap helper is waiting for this PID to exit so it can swap and relaunch
            try? await Task.sleep(for: .milliseconds(250))
            NSApplication.shared.terminate(nil)
        } catch {
            updateState = .failed(error.localizedDescription)
        }
    }

    private func isError(_ status: AgentStatus) -> Bool {
        if case .error = status { return true }
        return false
    }

    private func restartTimer() {
        refreshTask?.cancel()
        let interval = max(30, refreshIntervalSeconds)
        nextUpdateAt = Date().addingTimeInterval(TimeInterval(interval))
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.nextUpdateAt = Date().addingTimeInterval(TimeInterval(interval))
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { break }
                await self?.refresh()
            }
        }
    }

    private func restartUpdateTimer() {
        updateTimerTask?.cancel()
        guard automaticallyCheckForUpdates else { return }

        updateTimerTask = Task { [weak self] in
            // Initial silent check shortly after startup
            try? await Task.sleep(for: .seconds(12))
            guard !Task.isCancelled else { return }
            await self?.checkForUpdates(userInitiated: false)

            // Re-check every 6 hours
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6 * 3600))
                guard !Task.isCancelled else { break }
                await self?.checkForUpdates(userInitiated: false)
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

    private func applySimulatedQuota(
        to snapshots: [AgentQuotaSnapshot],
        preferredAgent: AgentKind,
        targetWindow: QuotaWindowKind,
        remaining: Double
    ) -> [AgentQuotaSnapshot] {
        var didMutate = false
        let activeCount = snapshots.filter(\.status.isActive).count
        let hasPreferred = snapshots.contains { $0.agent == preferredAgent && $0.status.isActive }
        return snapshots.map { snap in
            guard snap.status.isActive, !didMutate else { return snap }
            if hasPreferred && snap.agent != preferredAgent && activeCount > 1 {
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
                            resetAt: bucket.resetAt ?? Date().addingTimeInterval(targetWindow == .shortTerm ? 5940 : 172800),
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
                bonusInfo: snap.bonusInfo,
                fetchedAt: snap.fetchedAt
            )
        }
    }
}
