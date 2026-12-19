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
