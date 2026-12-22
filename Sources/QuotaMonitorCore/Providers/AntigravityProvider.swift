import Foundation

public protocol AgentQuotaProvider: Sendable {
    var kind: AgentKind { get }
    func fetchSnapshot() async -> AgentQuotaSnapshot
}

/// Fetches local Antigravity (`agy`) quota via `agy usage --json` and account details via `agy login --status`.
public final class AntigravityProvider: AgentQuotaProvider, Sendable {
    public let kind: AgentKind = .antigravity
    private let runner: CommandExecuting
    private let onboardingFilePath: String?

    public init(
        runner: CommandExecuting = SystemCommandRunner(),
        onboardingFilePath: String? = nil
    ) {
        self.runner = runner
        if let onboardingFilePath {
            self.onboardingFilePath = onboardingFilePath
        } else {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            self.onboardingFilePath = "\(home)/.gemini/antigravity-cli/cache/onboarding.json"
        }
    }

    public func fetchSnapshot() async -> AgentQuotaSnapshot {
        guard let agyPath = runner.findExecutable(named: "agy") else {
            if let desktopApp = runner.findInstalledDesktopApp(named: kind.companionDesktopApps) {
                return AgentQuotaSnapshot(agent: .antigravity, status: .cliMissing(detectedApp: desktopApp))
            }
            return AgentQuotaSnapshot(agent: .antigravity, status: .notInstalled)
        }

        async let usageResult = runner.run(
            executablePath: agyPath,
            arguments: ["usage", "--json"],
            timeout: 20.0
        )
        async let loginResult = runner.run(
            executablePath: agyPath,
            arguments: ["login", "--status"],
            timeout: 12.0
        )

        let (usage, login) = await (usageResult, loginResult)
        let tierHint = readOnboardingAccountTier()
        let loginText = login.stdout + "\n" + login.stderr
        let account = Self.parseLoginStatus(loginText, tierHint: tierHint)

        // If `agy usage --json` succeeded with valid quota groups, never discard it just because
        // `agy login --status` transiently failed or timed out.
        if !usage.timedOut,
           let groups = try? Self.parseUsageJSON(usage.stdout),
           !groups.isEmpty {
            return AgentQuotaSnapshot(
                agent: .antigravity,
                status: .active,
                account: account ?? AccountInfo(accountType: "Google OAuth", planBadge: tierHint),
                groups: groups
            )
        }

        // Only treat Antigravity as signed-out (.inactive) when CLI explicitly reports not logged in,
        // NOT on transient timeouts or backend stalls (which should surface as .error so the store
        // can retain the last good snapshot and auto-retry).
        let combinedLower = (loginText + "\n" + usage.stdout + "\n" + usage.stderr).lowercased()
        let explicitlySignedOut = !login.timedOut && login.exitCode != 0 && account == nil && (
            combinedLower.contains("not signed in")
            || combinedLower.contains("not logged in")
            || combinedLower.contains("run agy login")
            || combinedLower.contains("please login")
        )
        if explicitlySignedOut {
            return AgentQuotaSnapshot(
                agent: .antigravity,
                status: .inactive(reason: "Not signed in to Antigravity"),
                account: nil
            )
        }

        if usage.timedOut {
            return AgentQuotaSnapshot(
                agent: .antigravity,
                status: .error(message: "agy usage timed out"),
                account: account
            )
        }

        do {
            let groups = try Self.parseUsageJSON(usage.stdout)
            if groups.isEmpty {
                if usage.exitCode != 0 {
                    let errText = usage.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    let msg = errText.isEmpty ? "agy usage exited with status \(usage.exitCode)" : errText.components(separatedBy: .newlines).first ?? "agy usage failed"
                    return AgentQuotaSnapshot(
                        agent: .antigravity,
                        status: .error(message: msg),
                        account: account
                    )
                }
                return AgentQuotaSnapshot(
                    agent: .antigravity,
                    status: .inactive(reason: "No quota buckets returned"),
                    account: account
                )
            }
            return AgentQuotaSnapshot(
                agent: .antigravity,
                status: .active,
                account: account ?? AccountInfo(accountType: "Google OAuth", planBadge: tierHint),
                groups: groups
            )
        } catch {
            let errText = usage.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            let msg = errText.isEmpty ? error.localizedDescription : errText.components(separatedBy: .newlines).first ?? error.localizedDescription
            return AgentQuotaSnapshot(
                agent: .antigravity,
                status: .error(message: msg),
                account: account
            )
        }
    }

    private func readOnboardingAccountTier() -> String? {
        guard
            let path = onboardingFilePath,
            let data = FileManager.default.contents(atPath: path),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return nil
        }
        if let ent = json["enterpriseOnboardingComplete"] as? Bool, ent {
            return "Enterprise"
        }
        if let consumer = json["consumerOnboardingComplete"] as? Bool, consumer {
            return "Google AI"
        }
        return nil
    }

    // MARK: - Pure Parsers

    private struct UsageEnvelope: Decodable {
        let status: String?
        let command: CommandPayload?

        struct CommandPayload: Decodable {
            let name: String?
            let data: UsageData?
        }

        struct UsageData: Decodable {
            let description: String?
            let plan: String?
            let groups: [GroupDTO]?
        }

        struct GroupDTO: Decodable {
            let name: String
            let description: String?
            let buckets: [BucketDTO]
        }

        struct BucketDTO: Decodable {
            let id: String
            let name: String
            let description: String?
            let window: String?
            let remaining_fraction: Double
            let reset_time: String?
        }
    }

    public static func parseUsageJSON(_ raw: String) throws -> [QuotaGroup] {
        guard let data = JSONExtractor.extractJSONObject(from: raw) else {
            throw NSError(
                domain: "AntigravityProvider",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not locate JSON in agy usage output"]
            )
        }

        let decoder = JSONDecoder()
        let envelope = try decoder.decode(UsageEnvelope.self, from: data)
        if let status = envelope.status, !status.isEmpty, status.uppercased() != "SUCCESS" {
            throw NSError(
                domain: "AntigravityProvider",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "agy usage returned status \(status)"]
            )
        }
        guard let dtoGroups = envelope.command?.data?.groups else {
            return []
        }

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoFallback = ISO8601DateFormatter()
        isoFallback.formatOptions = [.withInternetDateTime]

        return dtoGroups.map { group in
            let subtitle = cleanGroupDescription(group.description)
            let buckets = group.buckets.map { b -> QuotaBucket in
                let windowKind = classifyWindow(window: b.window, name: b.name, id: b.id)
                let resetDate: Date? = b.reset_time.flatMap { rawDate in
                    guard !rawDate.isEmpty else { return nil }
                    return isoFormatter.date(from: rawDate) ?? isoFallback.date(from: rawDate)
                }
                let durationMins: Int? = switch windowKind {
                case .shortTerm: 300
                case .weekly: 10080
                case .other: nil
                }
                return QuotaBucket(
                    id: b.id,
                    title: b.name,
                    windowKind: windowKind,
                    windowDurationMinutes: durationMins,
                    remainingFraction: b.remaining_fraction,
                    resetAt: resetDate,
                    statusText: resetDate == nil && b.remaining_fraction >= 0.999 ? "Quota available" : nil
                )
            }
            .sorted { $0.windowKind.sortRank < $1.windowKind.sortRank }

            return QuotaGroup(
                id: group.name.lowercased().replacingOccurrences(of: " ", with: "-"),
                name: group.name,
                subtitle: subtitle,
                buckets: buckets
            )
        }
    }

    public static func parseLoginStatus(_ output: String, tierHint: String? = nil) -> AccountInfo? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let range = trimmed.range(of: "Signed in as ") else {
            return nil
        }
        let remainder = String(trimmed[range.upperBound...])
            .components(separatedBy: .newlines).first ?? ""
        let cleaned = remainder.trimmingCharacters(in: CharacterSet(charactersIn: " ."))

        if let openParen = cleaned.firstIndex(of: "("),
           let closeParen = cleaned.lastIndex(of: ")"),
           openParen < closeParen {
            let email = cleaned[..<openParen].trimmingCharacters(in: .whitespaces)
            let authType = cleaned[cleaned.index(after: openParen)..<closeParen]
                .trimmingCharacters(in: .whitespaces)
            return AccountInfo(
                email: email.isEmpty ? nil : email,
                accountType: authType.isEmpty ? "Google OAuth" : authType,
                planBadge: tierHint
            )
        }

        return AccountInfo(
            email: cleaned.isEmpty ? nil : cleaned,
            accountType: "Google OAuth",
            planBadge: tierHint
        )
    }

    private static func classifyWindow(window: String?, name: String, id: String) -> QuotaWindowKind {
        let joined = "\(window ?? "") \(name) \(id)".lowercased()
        if joined.contains("week") || joined.contains("7d") {
            return .weekly
        }
        if joined.contains("5h") || joined.contains("five hour") || joined.contains("daily") || joined.contains("day") {
            return .shortTerm
        }
        return .other
    }

    private static func cleanGroupDescription(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let prefix = "Models within this group: "
        if raw.hasPrefix(prefix) {
            return String(raw.dropFirst(prefix.count))
        }
        return raw
    }
}
