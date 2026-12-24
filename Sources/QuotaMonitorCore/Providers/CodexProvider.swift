import Foundation

/// Fetches local Codex quota and account info via the official `codex app-server --stdio` JSON-RPC protocol.
public final class CodexProvider: AgentQuotaProvider, Sendable {
    public let kind: AgentKind = .codex
    private let runner: CommandExecuting

    public init(runner: CommandExecuting = SystemCommandRunner()) {
        self.runner = runner
    }

    public func fetchSnapshot() async -> AgentQuotaSnapshot {
        guard let codexPath = runner.findExecutable(named: "codex") else {
            if let desktopApp = runner.findInstalledDesktopApp(named: kind.companionDesktopApps) {
                return AgentQuotaSnapshot(agent: .codex, status: .cliMissing(detectedApp: desktopApp))
            }
            return AgentQuotaSnapshot(agent: .codex, status: .notInstalled)
        }

        let responses = await runner.runJSONRPC(
            executablePath: codexPath,
            arguments: ["app-server", "--stdio"],
            initRequest: [
                "jsonrpc": "2.0",
                "id": 1,
                "method": "initialize",
                "params": [
                    "clientInfo": [
                        "name": "codeagents-quota-monitor",
                        "version": "1.0.0"
                    ]
                ]
            ],
            initializedNotification: [
                "jsonrpc": "2.0",
                "method": "initialized",
                "params": [String: String]()
            ],
            requests: [
                ["jsonrpc": "2.0", "id": 2, "method": "account/read", "params": [String: String]()],
                ["jsonrpc": "2.0", "id": 3, "method": "account/rateLimits/read", "params": [String: String]()],
                ["jsonrpc": "2.0", "id": 4, "method": "config/read", "params": [String: String]()]
            ],
            expectedResponseIDs: [2, 3, 4],
            timeout: 12.0
        )

        if responses.isEmpty {
            return AgentQuotaSnapshot(
                agent: .codex,
                status: .error(message: "Could not read status from codex app-server")
            )
        }

        return Self.parseRPCResponses(
            accountData: responses[2],
            rateLimitsData: responses[3],
            configData: responses[4]
        )
    }

    // MARK: - Pure RPC Parsers

    private struct RPCResponse<T: Decodable>: Decodable {
        let id: Int?
        let result: T?
        let error: RPCError?

        struct RPCError: Decodable {
            let message: String?
        }
    }

    private struct AccountReadResult: Decodable {
        let account: AccountDTO?
        let requiresOpenaiAuth: Bool?

        struct AccountDTO: Decodable {
            let type: String
            let email: String?
            let planType: String?
            let workspaceName: String?
        }
    }

    private struct RateLimitsReadResult: Decodable {
        let rateLimits: RateLimitSnapshotDTO?
        let rateLimitsByLimitId: [String: RateLimitSnapshotDTO]?
        let rateLimitResetCredits: ResetCreditsSummaryDTO?

        struct RateLimitSnapshotDTO: Decodable {
            let limitId: String?
            let limitName: String?
            let planType: String?
            let primary: RateLimitWindowDTO?
            let secondary: RateLimitWindowDTO?
        }

        struct RateLimitWindowDTO: Decodable {
            let usedPercent: Int
            let windowDurationMins: Int?
            let resetsAt: Int64?
        }

        struct ResetCreditsSummaryDTO: Decodable {
            let availableCount: Int
            let credits: [ResetCreditItemDTO]?
        }

        struct ResetCreditItemDTO: Decodable {
            let status: String?
            let title: String?
            let description: String?
            let expiresAt: Int64?
        }
    }

    private struct ConfigReadResult: Decodable {
        let config: ConfigDTO?

        struct ConfigDTO: Decodable {
            let model: String?
            let model_reasoning_effort: String?
        }
    }

    public static func parseRPCResponses(
        accountData: Data?,
        rateLimitsData: Data?,
        configData: Data?
    ) -> AgentQuotaSnapshot {
        let decoder = JSONDecoder()

        let accountResp = accountData.flatMap { try? decoder.decode(RPCResponse<AccountReadResult>.self, from: $0) }
        let rateResp = rateLimitsData.flatMap { try? decoder.decode(RPCResponse<RateLimitsReadResult>.self, from: $0) }
        let configResp = configData.flatMap { try? decoder.decode(RPCResponse<ConfigReadResult>.self, from: $0) }

        let modelNote = formatModelNote(
            model: configResp?.result?.config?.model,
            effort: configResp?.result?.config?.model_reasoning_effort
        )

        let rawAccount = accountResp?.result?.account
        let planTypeRaw = rawAccount?.planType ?? rateResp?.result?.rateLimits?.planType
        let accountInfo = buildAccountInfo(
            account: rawAccount,
            fallbackPlanType: planTypeRaw,
            modelNote: modelNote
        )

        if rawAccount == nil && accountResp?.result?.requiresOpenaiAuth == true {
            return AgentQuotaSnapshot(
                agent: .codex,
                status: .inactive(reason: "Not signed in to Codex"),
                account: accountInfo
            )
        }

        if let rpcError = rateResp?.error?.message {
            let lower = rpcError.lowercased()
            if lower.contains("not authenticated") || lower.contains("unauthorized") || lower.contains("sign in") || lower.contains("login") {
                return AgentQuotaSnapshot(
                    agent: .codex,
                    status: .inactive(reason: "Not signed in to Codex"),
                    account: accountInfo
                )
            }
            return AgentQuotaSnapshot(
                agent: .codex,
                status: .error(message: rpcError),
                account: accountInfo
            )
        }

        var groups: [QuotaGroup] = []
        if let byLimit = rateResp?.result?.rateLimitsByLimitId, !byLimit.isEmpty {
            let sortedKeys = byLimit.keys.sorted { lhs, rhs in
                if lhs == "codex" { return true }
                if rhs == "codex" { return false }
                return lhs < rhs
            }
            for key in sortedKeys {
                if let snap = byLimit[key] {
                    let buckets = extractBuckets(from: snap, prefix: key)
                    if !buckets.isEmpty {
                        let name = snap.limitName ?? (key == "codex" ? "Codex Usage" : key.capitalized)
                        groups.append(QuotaGroup(id: key, name: name, subtitle: nil, buckets: buckets))
                    }
                }
            }
        } else if let primarySnap = rateResp?.result?.rateLimits {
            let buckets = extractBuckets(from: primarySnap, prefix: primarySnap.limitId ?? "codex")
            if !buckets.isEmpty {
                groups.append(
                    QuotaGroup(
                        id: primarySnap.limitId ?? "codex",
                        name: primarySnap.limitName ?? "Codex Usage",
                        subtitle: nil,
                        buckets: buckets
                    )
                )
            }
        }

        let bonusBadge: String?
        let bonusInfo: BonusCreditInfo?
        if let resetCredits = rateResp?.result?.rateLimitResetCredits, resetCredits.availableCount > 0 {
            let creditCount = resetCredits.availableCount
            let label = creditCount == 1 ? "1 free reset credit" : "\(creditCount) free reset credits"
            let availableItems = (resetCredits.credits ?? []).filter { item in
                item.status == nil || item.status?.lowercased() == "available"
            }
            let primaryTitle = availableItems.first?.title?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTitle = (primaryTitle?.isEmpty == false ? primaryTitle! : "Full reset (Weekly + 5 hr)")
            let earliestExpiry = availableItems
                .compactMap(\.expiresAt)
                .min()
                .map { Date(timeIntervalSince1970: TimeInterval($0)) }

            bonusBadge = label
            bonusInfo = BonusCreditInfo(
                label: label,
                title: resolvedTitle,
                summary: "Instantly restores your 5h and Weekly Codex limits back to 100% when you hit a cap.",
                howToUse: "Run /usage in Codex CLI → Redeem reset, or redeem in Codex Usage settings.",
                expiresAt: earliestExpiry,
                actionURL: URL(string: "https://chatgpt.com/codex/settings/usage"),
                actionLabel: "Open Usage Settings"
            )
        } else {
            bonusBadge = nil
            bonusInfo = nil
        }

        if groups.isEmpty {
            if rawAccount?.type == "apiKey" {
                return AgentQuotaSnapshot(
                    agent: .codex,
                    status: .inactive(reason: "API key billing (no rolling quota windows)"),
                    account: accountInfo,
                    bonusBadge: bonusBadge,
                    bonusInfo: bonusInfo
                )
            }
            return AgentQuotaSnapshot(
                agent: .codex,
                status: .inactive(reason: "No rate limit windows reported"),
                account: accountInfo,
                bonusBadge: bonusBadge,
                bonusInfo: bonusInfo
            )
        }

        return AgentQuotaSnapshot(
            agent: .codex,
            status: .active,
            account: accountInfo,
            groups: groups,
            bonusBadge: bonusBadge,
            bonusInfo: bonusInfo
        )
    }

    private static func extractBuckets(
        from snap: RateLimitsReadResult.RateLimitSnapshotDTO,
        prefix: String
    ) -> [QuotaBucket] {
        var result: [QuotaBucket] = []

        if let primary = snap.primary {
            let kind = classifyWindow(minutes: primary.windowDurationMins, fallback: .shortTerm)
            let remaining = Double(max(0, min(100, 100 - primary.usedPercent))) / 100.0
            result.append(
                QuotaBucket(
                    id: "\(prefix)-primary",
                    title: windowTitle(for: primary.windowDurationMins, kind: kind),
                    windowKind: kind,
                    windowDurationMinutes: primary.windowDurationMins,
                    remainingFraction: remaining,
                    resetAt: primary.resetsAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
                )
            )
        }

        if let secondary = snap.secondary {
            let kind = classifyWindow(minutes: secondary.windowDurationMins, fallback: .weekly)
            let remaining = Double(max(0, min(100, 100 - secondary.usedPercent))) / 100.0
            result.append(
                QuotaBucket(
                    id: "\(prefix)-secondary",
                    title: windowTitle(for: secondary.windowDurationMins, kind: kind),
                    windowKind: kind,
                    windowDurationMinutes: secondary.windowDurationMins,
                    remainingFraction: remaining,
                    resetAt: secondary.resetsAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
                )
            )
        }

        return result.sorted { $0.windowKind.sortRank < $1.windowKind.sortRank }
    }

    private static func classifyWindow(minutes: Int?, fallback: QuotaWindowKind) -> QuotaWindowKind {
        guard let minutes else { return fallback }
        if minutes >= 7200 {
            return .weekly
        }
        return .shortTerm
    }

    private static func windowTitle(for minutes: Int?, kind: QuotaWindowKind) -> String {
        guard let minutes else {
            return kind == .weekly ? "Weekly Limit" : "5h Limit"
        }
        if minutes == 300 { return "5h Limit" }
        if minutes == 1440 { return "Daily Limit" }
        if minutes == 10080 { return "Weekly Limit" }
        if minutes % 1440 == 0 {
            return "\(minutes / 1440)d Limit"
        }
        if minutes % 60 == 0 {
            return "\(minutes / 60)h Limit"
        }
        return "\(minutes)m Limit"
    }

    private static func buildAccountInfo(
        account: AccountReadResult.AccountDTO?,
        fallbackPlanType: String?,
        modelNote: String?
    ) -> AccountInfo? {
        guard let account else {
            if let fallbackPlanType {
                return AccountInfo(
                    accountType: "ChatGPT",
                    planBadge: formatPlanName(fallbackPlanType),
                    detailNote: modelNote
                )
            }
            return nil
        }

        let typeLabel: String
        let planBadge: String?

        switch account.type {
        case "chatgpt":
            typeLabel = "ChatGPT"
            let basePlan = formatPlanName(account.planType ?? fallbackPlanType)
            if let ws = account.workspaceName, !ws.isEmpty {
                planBadge = basePlan.map { "\($0) · \(ws)" } ?? ws
            } else {
                planBadge = basePlan
            }
        case "apiKey":
            typeLabel = "OpenAI API Key"
            planBadge = "Pay-as-you-go"
        case "amazonBedrock":
            typeLabel = "Amazon Bedrock"
            planBadge = "Cloud"
        case "gcp":
            typeLabel = "Google Vertex AI"
            planBadge = "Cloud"
        default:
            typeLabel = account.type.capitalized
            planBadge = formatPlanName(account.planType)
        }

        return AccountInfo(
            email: account.email,
            accountType: typeLabel,
            planBadge: planBadge,
            detailNote: modelNote
        )
    }

    public static func formatPlanName(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty, raw != "unknown" else { return nil }
        switch raw.lowercased() {
        case "free": return "Free"
        case "go": return "Go"
        case "plus": return "Plus"
        case "pro": return "Pro"
        case "prolite": return "Pro Lite"
        case "promax": return "Pro Max"
        case "team": return "Team"
        case "business", "self_serve_business_prolite", "self_serve_business_usage_based": return "Business"
        case "enterprise", "ent26", "enterprise_cbp_automation", "enterprise_cbp_usage_based": return "Enterprise"
        case "edu": return "Edu"
        case "edu_plus": return "Edu Plus"
        case "edu_pro": return "Edu Pro"
        default: return raw.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private static func formatModelNote(model: String?, effort: String?) -> String? {
        guard let model, !model.isEmpty else { return nil }
        let prettyModel = model
            .split(separator: "-")
            .map { part in
                let s = String(part)
                if s.lowercased() == "gpt" { return "GPT" }
                if s.lowercased() == "o1" || s.lowercased() == "o3" || s.lowercased() == "o4" { return s }
                return s.prefix(1).uppercased() + s.dropFirst()
            }
            .joined(separator: "-")

        if let effort, !effort.isEmpty {
            return "\(prettyModel) (reasoning \(effort))"
        }
        return prettyModel
    }
}
