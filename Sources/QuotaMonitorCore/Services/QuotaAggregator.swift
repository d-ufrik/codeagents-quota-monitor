import Foundation

/// Coordinates concurrent fetching across all local coding agent providers.
public final class QuotaAggregator: Sendable {
    private let providers: [AgentQuotaProvider]

    public init(providers: [AgentQuotaProvider]? = nil) {
        if let providers {
            self.providers = providers
        } else {
            let runner = SystemCommandRunner()
            self.providers = [
                AntigravityProvider(runner: runner),
                CodexProvider(runner: runner),
                ClaudeProvider(runner: runner)
            ]
        }
    }

    public func fetchAll() async -> [AgentQuotaSnapshot] {
        await withTaskGroup(of: AgentQuotaSnapshot.self) { group in
            for provider in providers {
                group.addTask {
                    await provider.fetchSnapshot()
                }
            }
            var collected: [AgentQuotaSnapshot] = []
            for await snap in group {
                collected.append(snap)
            }
            let order = AgentKind.allCases
            return collected.sorted { lhs, rhs in
                (order.firstIndex(of: lhs.agent) ?? 99) < (order.firstIndex(of: rhs.agent) ?? 99)
            }
        }
    }
}

/// Pure reconciliation helper that prevents single transient CLI/network timeouts from wiping
/// out an agent's previously valid quota bars while scheduling a fast retry.
public enum QuotaRefreshReconciler {
    public struct Result: Sendable {
        public let snapshots: [AgentQuotaSnapshot]
        public let errorCounts: [AgentKind: Int]
        public let needsFastRetry: Bool
    }

    public static func reconcile(
        previous: [AgentQuotaSnapshot],
        fetched: [AgentQuotaSnapshot],
        errorCounts: [AgentKind: Int],
        maxTransientRetries: Int = 2
    ) -> Result {
        let prevByAgent = Dictionary(uniqueKeysWithValues: previous.map { ($0.agent, $0) })
        var nextCounts = errorCounts
        var merged: [AgentQuotaSnapshot] = []
        var needsFastRetry = false

        for snap in fetched {
            switch snap.status {
            case .error:
                let count = (nextCounts[snap.agent] ?? 0) + 1
                nextCounts[snap.agent] = count
                if let prev = prevByAgent[snap.agent], prev.status.isActive, count <= maxTransientRetries {
                    // Retain last known good active snapshot through transient backend timeouts
                    merged.append(prev)
                    needsFastRetry = true
                } else {
                    merged.append(snap)
                }

            case .active:
                nextCounts[snap.agent] = 0
                // Preserve known account email/details if a partial sub-call (e.g. login --status) transiently timed out
                if snap.account?.email == nil,
                   let prev = prevByAgent[snap.agent],
                   prev.status.isActive,
                   let prevAccount = prev.account,
                   prevAccount.email != nil {
                    merged.append(
                        AgentQuotaSnapshot(
                            agent: snap.agent,
                            status: snap.status,
                            account: prevAccount,
                            groups: snap.groups,
                            bonusBadge: snap.bonusBadge,
                            bonusInfo: snap.bonusInfo,
                            fetchedAt: snap.fetchedAt
                        )
                    )
                } else {
                    merged.append(snap)
                }

            default:
                nextCounts[snap.agent] = 0
                merged.append(snap)
            }
        }

        return Result(snapshots: merged, errorCounts: nextCounts, needsFastRetry: needsFastRetry)
    }
}
