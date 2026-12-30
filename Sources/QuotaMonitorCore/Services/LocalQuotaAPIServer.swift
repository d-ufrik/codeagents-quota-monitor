import Foundation
import Network

// MARK: - Lightweight Local Quota API Payloads

public struct QuotaAPIBonusCreditPayload: Codable, Sendable, Equatable {
    public let label: String
    public let title: String
    public let summary: String
    public let howToUse: String
    public let expiresAt: String?
    public let actionURL: String?
    public let actionLabel: String?
}

public struct QuotaAPIAccountPayload: Codable, Sendable, Equatable {
    public let email: String?
    public let accountType: String
    public let planBadge: String?
    public let detailNote: String?
}

public struct QuotaAPIBucketPayload: Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let window: String
    public let windowLabel: String
    public let windowDurationMinutes: Int?
    public let remainingFraction: Double
    public let remainingPercent: Double
    public let isDepleted: Bool
    public let severity: String
    public let resetAt: String?
    public let resetInSeconds: Int?
    public let resetDescription: String
    public let statusText: String?
}

public struct QuotaAPIGroupPayload: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let subtitle: String?
    public let buckets: [QuotaAPIBucketPayload]
}

public struct QuotaAPIAgentPayload: Codable, Sendable, Equatable {
    public let agent: String
    public let displayName: String
    public let cliName: String
    public let status: String
    public let statusDetail: String?
    public let active: Bool
    public let accountType: String?
    public let planBadge: String?
    public let detailNote: String?
    public let account: QuotaAPIAccountPayload?
    public let lowestShortTermPercent: Double?
    public let lowestWeeklyPercent: Double?
    public let bonusCredit: String?
    public let bonusInfo: QuotaAPIBonusCreditPayload?
    public let fetchedAt: String
    public let groups: [QuotaAPIGroupPayload]
}

public struct QuotaAPIAllResponse: Codable, Sendable, Equatable {
    public let version: String
    public let lastUpdated: String?
    public let nextUpdateAt: String?
    public let agents: [QuotaAPIAgentPayload]
}

public struct QuotaAPIHealthResponse: Codable, Sendable, Equatable {
    public let ok: Bool
    public let version: String
    public let port: Int
    public let lastUpdated: String?
}

// MARK: - Pure Router (unit-testable without sockets)

public enum QuotaAPIRouter {
    public static func resolveAgent(alias raw: String) -> AgentKind? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "agy", "antigravity", "gemini":
            return .antigravity
        case "codex", "cdx", "openai":
            return .codex
        case "claude", "claude-code", "claudecode", "cld", "anthropic":
            return .claude
        default:
            return nil
        }
    }

    public static func makeAllResponse(
        snapshots: [AgentQuotaSnapshot],
        version: String,
        lastUpdated: Date?,
        nextUpdateAt: Date?,
        now: Date = Date()
    ) -> QuotaAPIAllResponse {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let agentPayloads = snapshots.map { snap -> QuotaAPIAgentPayload in
            let statusLabel: String
            let statusDetail: String?
            switch snap.status {
            case .active:
                statusLabel = "active"
                statusDetail = nil
            case .inactive(let reason):
                statusLabel = "inactive"
                statusDetail = reason
            case .cliMissing(let detectedApp):
                statusLabel = "cli_missing"
                statusDetail = "\(detectedApp) installed; \(snap.agent.cliName) CLI missing"
            case .notInstalled:
                statusLabel = "not_installed"
                statusDetail = "\(snap.agent.cliName) CLI not found"
            case .error(let message):
                statusLabel = "error"
                statusDetail = message
            }

            let groups = snap.groups.map { group in
                QuotaAPIGroupPayload(
                    id: group.id,
                    name: group.name,
                    subtitle: group.subtitle,
                    buckets: group.buckets.map { b in
                        let sev = b.severity()
                        let sevString: String = switch sev {
                        case .healthy: "healthy"
                        case .warning: "warning"
                        case .critical: "critical"
                        }
                        let secsUntilReset = b.resetAt.map { max(0, Int($0.timeIntervalSince(now).rounded())) }
                        return QuotaAPIBucketPayload(
                            id: b.id,
                            title: b.title,
                            window: b.windowKind.shortBadge,
                            windowLabel: b.windowKind.displayLabel,
                            windowDurationMinutes: b.windowDurationMinutes,
                            remainingFraction: b.remainingFraction,
                            remainingPercent: (b.remainingFraction * 1000.0).rounded() / 10.0,
                            isDepleted: b.isDepleted,
                            severity: sevString,
                            resetAt: b.resetAt.map { iso.string(from: $0) },
                            resetInSeconds: secsUntilReset,
                            resetDescription: QuotaFormatting.resetDescription(
                                for: b.resetAt,
                                statusText: b.statusText,
                                windowKind: b.windowKind,
                                now: now
                            ),
                            statusText: b.statusText
                        )
                    }
                )
            }

            let accountPayload = snap.account.map { acc in
                QuotaAPIAccountPayload(
                    email: acc.email,
                    accountType: acc.accountType,
                    planBadge: acc.planBadge,
                    detailNote: acc.detailNote
                )
            }

            let bonusPayload = snap.bonusInfo.map { info in
                QuotaAPIBonusCreditPayload(
                    label: info.label,
                    title: info.title,
                    summary: info.summary,
                    howToUse: info.howToUse,
                    expiresAt: info.expiresAt.map { iso.string(from: $0) },
                    actionURL: info.actionURL?.absoluteString,
                    actionLabel: info.actionLabel
                )
            }

            let shortPct = snap.lowestRemaining(for: .shortTerm).map { ($0 * 1000.0).rounded() / 10.0 }
            let weeklyPct = snap.lowestRemaining(for: .weekly).map { ($0 * 1000.0).rounded() / 10.0 }

            return QuotaAPIAgentPayload(
                agent: snap.agent.rawValue,
                displayName: snap.agent.displayName,
                cliName: snap.agent.cliName,
                status: statusLabel,
                statusDetail: statusDetail,
                active: snap.status.isActive,
                accountType: snap.account?.accountType,
                planBadge: snap.account?.planBadge,
                detailNote: snap.account?.detailNote,
                account: accountPayload,
                lowestShortTermPercent: shortPct,
                lowestWeeklyPercent: weeklyPct,
                bonusCredit: snap.bonusBadge,
                bonusInfo: bonusPayload,
                fetchedAt: iso.string(from: snap.fetchedAt),
                groups: groups
            )
        }

        return QuotaAPIAllResponse(
            version: version,
            lastUpdated: lastUpdated.map { iso.string(from: $0) },
            nextUpdateAt: nextUpdateAt.map { iso.string(from: $0) },
            agents: agentPayloads
        )
    }

    public static func handle(
        path rawPath: String,
        snapshots: [AgentQuotaSnapshot],
        version: String,
        port: Int,
        lastUpdated: Date?,
        nextUpdateAt: Date?
    ) -> (statusCode: Int, statusText: String, body: Data) {
        let pathOnly = rawPath.split(separator: "?", maxSplits: 1).first.map(String.init) ?? rawPath
        let trimmed = pathOnly.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]

        if trimmed.isEmpty || trimmed == "quotas" || trimmed == "v1/quotas" {
            let payload = makeAllResponse(
                snapshots: snapshots,
                version: version,
                lastUpdated: lastUpdated,
                nextUpdateAt: nextUpdateAt
            )
            let data = (try? encoder.encode(payload)) ?? Data("{}".utf8)
            return (200, "OK", data)
        }

        if trimmed == "health" || trimmed == "v1/health" {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime]
            let payload = QuotaAPIHealthResponse(
                ok: true,
                version: version,
                port: port,
                lastUpdated: lastUpdated.map { iso.string(from: $0) }
            )
            let data = (try? encoder.encode(payload)) ?? Data("{\"ok\":true}".utf8)
            return (200, "OK", data)
        }

        let parts = trimmed.split(separator: "/").map(String.init)
        let agentAlias: String?
        if parts.count == 2 && parts[0] == "quotas" {
            agentAlias = parts[1]
        } else if parts.count == 3 && parts[0] == "v1" && parts[1] == "quotas" {
            agentAlias = parts[2]
        } else {
            agentAlias = nil
        }

        if let agentAlias {
            guard let kind = resolveAgent(alias: agentAlias) else {
                let err = "{\"error\":\"unknown_agent\",\"agent\":\"\(escapeJSON(agentAlias))\",\"supported\":[\"agy\",\"antigravity\",\"codex\",\"claude\"]}"
                return (404, "Not Found", Data(err.utf8))
            }
            let all = makeAllResponse(
                snapshots: snapshots,
                version: version,
                lastUpdated: lastUpdated,
                nextUpdateAt: nextUpdateAt
            )
            if let match = all.agents.first(where: { $0.agent == kind.rawValue }) {
                let data = (try? encoder.encode(match)) ?? Data("{}".utf8)
                return (200, "OK", data)
            }
            let err = "{\"error\":\"agent_not_available\",\"agent\":\"\(kind.rawValue)\"}"
            return (404, "Not Found", Data(err.utf8))
        }

        let err = "{\"error\":\"not_found\",\"endpoints\":[\"/health\",\"/quotas\",\"/quotas/{agent}\"]}"
        return (404, "Not Found", Data(err.utf8))
    }

    private static func escapeJSON(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }
}

// MARK: - Loopback HTTP Server State

public enum LocalAPIState: Equatable, Sendable {
    case stopped
    case running(port: Int)
    case failed(String)
}

/// Lightweight, zero-dependency loopback (`127.0.0.1`) HTTP server powered by `Network.framework`.
/// Serves cached in-memory quota JSON with sub-millisecond latency and never invokes CLIs per request.
public final class LocalQuotaAPIServer: @unchecked Sendable {
    public static let defaultPort: Int = 47821

    private let queue = DispatchQueue(label: "io.github.d-ufrik.codeagents-quota-monitor.api", qos: .userInitiated)
    private let lock = NSLock()
    private let version: String
    private var listener: NWListener?
    private var activePort: Int = LocalQuotaAPIServer.defaultPort

    private var snapshots: [AgentQuotaSnapshot] = []
    private var lastUpdated: Date?
    private var nextUpdateAt: Date?
    private var cacheFileURL: URL?

    public var onStateChange: (@Sendable (LocalAPIState) -> Void)?

    public init(version: String, cacheFileURL: URL? = nil) {
        self.version = version
        self.cacheFileURL = cacheFileURL
    }

    deinit {
        stop()
    }

    public func setCacheFileURL(_ url: URL?) {
        lock.lock()
        self.cacheFileURL = url
        lock.unlock()
    }

    public func updateSnapshot(
        snapshots: [AgentQuotaSnapshot],
        lastUpdated: Date?,
        nextUpdateAt: Date?
    ) {
        lock.lock()
        self.snapshots = snapshots
        self.lastUpdated = lastUpdated
        self.nextUpdateAt = nextUpdateAt
        let targetCacheURL = self.cacheFileURL
        lock.unlock()

        if let targetCacheURL, !snapshots.isEmpty {
            let payload = QuotaAPIRouter.makeAllResponse(
                snapshots: snapshots,
                version: version,
                lastUpdated: lastUpdated,
                nextUpdateAt: nextUpdateAt
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            if let data = try? encoder.encode(payload) {
                let fm = FileManager.default
                let parent = targetCacheURL.deletingLastPathComponent()
                if fm.fileExists(atPath: parent.path) {
                    try? data.write(to: targetCacheURL, options: .atomic)
                }
            }
        }
    }

    public func start(port: Int) {
        guard (1024...65535).contains(port), let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            onStateChange?(.failed("Port must be between 1024 and 65535"))
            return
        }

        stop()
        activePort = port

        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            params.requiredLocalEndpoint = NWEndpoint.hostPort(
                host: NWEndpoint.Host("127.0.0.1"),
                port: nwPort
            )

            let listener = try NWListener(using: params)
            self.listener = listener

            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.onStateChange?(.running(port: port))
                case .failed(let error):
                    self.onStateChange?(.failed("Port \(port) unavailable: \(error.localizedDescription)"))
                case .cancelled:
                    break
                default:
                    break
                }
            }

            listener.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }

            listener.start(queue: queue)
        } catch {
            onStateChange?(.failed("Could not start on port \(port): \(error.localizedDescription)"))
        }
    }

    public func stop() {
        if let existing = listener {
            existing.stateUpdateHandler = nil
            existing.newConnectionHandler = nil
            existing.cancel()
            listener = nil
        }
        onStateChange?(.stopped)
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self else {
                connection.cancel()
                return
            }

            let requestText = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let firstLine = requestText.components(separatedBy: "\r\n").first ?? ""
            let parts = firstLine.split(separator: " ")
            let method = parts.first.map(String.init) ?? "GET"
            let path = parts.count >= 2 ? String(parts[1]) : "/quotas"

            let statusCode: Int
            let statusText: String
            let body: Data

            if method != "GET" && method != "HEAD" {
                statusCode = 405
                statusText = "Method Not Allowed"
                body = Data("{\"error\":\"method_not_allowed\"}".utf8)
            } else {
                self.lock.lock()
                let currentSnapshots = self.snapshots
                let currentUpdated = self.lastUpdated
                let currentNext = self.nextUpdateAt
                let currentPort = self.activePort
                self.lock.unlock()

                let result = QuotaAPIRouter.handle(
                    path: path,
                    snapshots: currentSnapshots,
                    version: self.version,
                    port: currentPort,
                    lastUpdated: currentUpdated,
                    nextUpdateAt: currentNext
                )
                statusCode = result.statusCode
                statusText = result.statusText
                body = result.body
            }

            let responseBody = (method == "HEAD") ? Data() : body
            let headers = [
                "HTTP/1.1 \(statusCode) \(statusText)",
                "Content-Type: application/json; charset=utf-8",
                "Content-Length: \(body.count)",
                "Cache-Control: no-store",
                "Connection: close",
                "",
                ""
            ].joined(separator: "\r\n")

            var response = Data(headers.utf8)
            response.append(responseBody)

            connection.send(content: response, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }
}
