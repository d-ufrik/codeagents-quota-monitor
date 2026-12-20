import Foundation

/// Checks local Claude Code (`claude`) authentication status via `claude auth status`
/// and gracefully supports both inactive (not signed in) and active subscription accounts.
public final class ClaudeProvider: AgentQuotaProvider, Sendable {
    public let kind: AgentKind = .claude
    private let runner: CommandExecuting

    public init(runner: CommandExecuting = SystemCommandRunner()) {
        self.runner = runner
    }

    public func fetchSnapshot() async -> AgentQuotaSnapshot {
        guard let claudePath = runner.findExecutable(named: "claude") else {
            if let desktopApp = runner.findInstalledDesktopApp(named: kind.companionDesktopApps) {
                return AgentQuotaSnapshot(agent: .claude, status: .cliMissing(detectedApp: desktopApp))
            }
            return AgentQuotaSnapshot(agent: .claude, status: .notInstalled)
        }

        let authResult = await runner.run(
            executablePath: claudePath,
            arguments: ["auth", "status"],
            timeout: 10.0
        )

        if authResult.timedOut {
            return AgentQuotaSnapshot(
                agent: .claude,
                status: .error(message: "claude auth status timed out")
            )
        }

        return Self.parseAuthStatus(authResult.stdout + "\n" + authResult.stderr)
    }

    private struct AuthStatusDTO: Decodable {
        let loggedIn: Bool
        let authMethod: String?
        let apiProvider: String?
        let email: String?
        let orgName: String?
        let subscriptionType: String?
        let billingType: String?
    }

    public static func parseAuthStatus(_ raw: String) -> AgentQuotaSnapshot {
        guard let data = JSONExtractor.extractJSONObject(from: raw),
              let dto = try? JSONDecoder().decode(AuthStatusDTO.self, from: data)
        else {
            return AgentQuotaSnapshot(
                agent: .claude,
                status: .inactive(reason: "Not signed in")
            )
        }

        guard dto.loggedIn else {
            return AgentQuotaSnapshot(
                agent: .claude,
                status: .inactive(reason: "No active account"),
                account: AccountInfo(
                    email: nil,
                    accountType: "Anthropic",
                    planBadge: "Not Signed In"
                )
            )
        }

        let planBadge = formatSubscription(dto.subscriptionType ?? dto.billingType ?? dto.orgName)
        let authLabel = formatAuthMethod(dto.authMethod, provider: dto.apiProvider)

        let account = AccountInfo(
            email: dto.email,
            accountType: authLabel,
            planBadge: planBadge,
            detailNote: dto.orgName
        )

        return AgentQuotaSnapshot(
            agent: .claude,
            status: .active,
            account: account,
            groups: []
        )
    }

    private static func formatSubscription(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return "Active" }
        switch raw.lowercased() {
        case "pro": return "Claude Pro"
        case "max", "max_5x", "max_20x": return raw.replacingOccurrences(of: "_", with: " ").capitalized
        case "team": return "Team"
        case "enterprise": return "Enterprise"
        default: return raw.capitalized
        }
    }

    private static func formatAuthMethod(_ method: String?, provider: String?) -> String {
        switch (method?.lowercased(), provider?.lowercased()) {
        case ("claudeai", _), ("oauth", _): return "Claude OAuth"
        case ("apikey", _), ("api_key", _): return "Anthropic API Key"
        case (_, "bedrock"): return "Amazon Bedrock"
        case (_, "vertex"): return "Google Vertex AI"
        default: return "Anthropic"
        }
    }
}
