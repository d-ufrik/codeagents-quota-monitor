import Foundation
import Testing
@testable import QuotaMonitorCore

/// Deterministic mock runner that simulates machines with missing CLIs,
/// partially installed CLIs, signed-out accounts, and failing subprocesses.
private final class MockCommandRunner: CommandExecuting, Sendable {
    let installedTools: Set<String>
    let installedDesktopApps: Set<String>
    let commandResponses: [String: CommandResult]
    let rpcResponses: [String: [Int: Data]]

    init(
        installedTools: Set<String>,
        installedDesktopApps: Set<String> = [],
        commandResponses: [String: CommandResult] = [:],
        rpcResponses: [String: [Int: Data]] = [:]
    ) {
        self.installedTools = installedTools
        self.installedDesktopApps = installedDesktopApps
        self.commandResponses = commandResponses
        self.rpcResponses = rpcResponses
    }

    func findExecutable(named name: String) -> String? {
        installedTools.contains(name) ? "/mock/bin/\(name)" : nil
    }

    func findInstalledDesktopApp(named appNames: [String]) -> String? {
        appNames.first { installedDesktopApps.contains($0) }
    }

    func run(executablePath: String, arguments: [String], timeout: TimeInterval) async -> CommandResult {
        let name = URL(fileURLWithPath: executablePath).lastPathComponent
        let key = "\(name) \(arguments.joined(separator: " "))"
        return commandResponses[key] ?? CommandResult(stdout: "", stderr: "unexpected command", exitCode: 1)
    }

    func runJSONRPC(
        executablePath: String,
        arguments: [String],
        initRequest: [String: Any],
        initializedNotification: [String: Any]?,
        requests: [[String: Any]],
        expectedResponseIDs: Set<Int>,
        timeout: TimeInterval
    ) async -> [Int: Data] {
        let name = URL(fileURLWithPath: executablePath).lastPathComponent
        return rpcResponses[name] ?? [:]
    }
}

@Suite("Provider Resilience for Missing or Failing CLIs")
struct ProviderResilienceTests {
    private static let sampleAgyUsageJSON = """
    {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","description":"Models within this group: Gemini Neon","buckets":[{"id":"gemini-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":0.72,"reset_time":"2026-12-19T22:20:25Z"},{"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0.91,"reset_time":"2026-12-25T23:21:36Z"}]}]}}}
    """

    private static let sampleCodexAccount = """
    {"id":2,"result":{"account":{"type":"chatgpt","email":"dev@example.dev","planType":"plus","workspaceName":null},"requiresOpenaiAuth":true}}
    """.data(using: .utf8)!

    private static let sampleCodexRates = """
    {"id":3,"result":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":12,"windowDurationMins":300,"resetsAt":1797732734},"secondary":{"usedPercent":5,"windowDurationMins":10080,"resetsAt":1798173403},"planType":"plus"}}}
    """.data(using: .utf8)!

    private static let sampleCodexConfig = """
    {"id":4,"result":{"config":{"model":"gpt-6-luna","model_reasoning_effort":"high"}}}
    """.data(using: .utf8)!

    @Test("Handles machine with ZERO coding agent CLIs installed without failing")
    func zeroAgentsInstalled() async {
        let mock = MockCommandRunner(installedTools: [])
        let aggregator = QuotaAggregator(providers: [
            AntigravityProvider(runner: mock, onboardingFilePath: "/nonexistent/onboarding.json"),
            CodexProvider(runner: mock),
            ClaudeProvider(runner: mock)
        ])

        let snapshots = await aggregator.fetchAll()
        #expect(snapshots.count == 3)
        #expect(snapshots.allSatisfy { $0.status == .notInstalled })

        let summary = AggregatedQuotaSummary.compute(from: snapshots)
        #expect(summary.activeAgentCount == 0)
        #expect(summary.overallSeverity == .healthy)
        #expect(summary.criticalAlerts.isEmpty)

        // Icon renders cleanly in idle state without crashing
        for style in MenuBarDisplayStyle.allCases {
            let metrics = MenuBarIconRenderer.describe(summary: summary, style: style)
            #expect(metrics.displayedAgentCount == 0)
            #expect(metrics.modeDescription == "no-active-agents")
            let img = MenuBarIconRenderer.render(summary: summary, style: style)
            #expect(img.size.width == 22)
            #expect(img.size.height == 18)
        }

        // Tooltip accurately reports no active accounts once fetched
        let tooltip = QuotaFormatting.menuBarTooltip(
            snapshots: [],
            summary: summary,
            lastUpdated: Date()
        )
        #expect(tooltip.contains("No active coding agent accounts"))
    }

    @Test("Works cleanly when ONLY Codex is installed (Antigravity and Claude missing)")
    func onlyCodexInstalled() async {
        let mock = MockCommandRunner(
            installedTools: ["codex"],
            rpcResponses: [
                "codex": [
                    2: Self.sampleCodexAccount,
                    3: Self.sampleCodexRates,
                    4: Self.sampleCodexConfig
                ]
            ]
        )
        let aggregator = QuotaAggregator(providers: [
            AntigravityProvider(runner: mock, onboardingFilePath: "/nonexistent/onboarding.json"),
            CodexProvider(runner: mock),
            ClaudeProvider(runner: mock)
        ])

        let snapshots = await aggregator.fetchAll()
        #expect(snapshots[0].status == .notInstalled) // agy
        #expect(snapshots[1].status == .active)       // codex
        #expect(snapshots[2].status == .notInstalled) // claude

        let summary = AggregatedQuotaSummary.compute(from: snapshots)
        #expect(summary.activeAgentCount == 1)
        #expect(summary.overallSeverity == .healthy)

        let singleMetrics = MenuBarIconRenderer.describe(summary: summary, style: .singleIcon)
        #expect(singleMetrics.displayedAgentCount == 1)
        let perAgentMetrics = MenuBarIconRenderer.describe(summary: summary, style: .allAgents)
        #expect(perAgentMetrics.displayedAgentCount == 1)
    }

    @Test("One failing or timed-out CLI never breaks healthy agents")
    func oneFailingCLIDoesNotBreakOthers() async {
        let mock = MockCommandRunner(
            installedTools: ["agy", "codex"],
            commandResponses: [
                "agy usage --json": CommandResult(stdout: Self.sampleAgyUsageJSON, stderr: "", exitCode: 0),
                "agy login --status": CommandResult(stdout: "Signed in as dev@example.com (Google OAuth).\n", stderr: "", exitCode: 0)
            ],
            // codex installed, but RPC returns empty (simulating crash/timeout)
            rpcResponses: ["codex": [:]]
        )
        let aggregator = QuotaAggregator(providers: [
            AntigravityProvider(runner: mock, onboardingFilePath: "/nonexistent/onboarding.json"),
            CodexProvider(runner: mock),
            ClaudeProvider(runner: mock)
        ])

        let snapshots = await aggregator.fetchAll()
        #expect(snapshots[0].status == .active)
        if case .error = snapshots[1].status {
            // Expected graceful error for broken codex
        } else {
            Issue.record("Expected codex to report .error, got \(snapshots[1].status)")
        }
        #expect(snapshots[2].status == .notInstalled)

        // Antigravity remains healthy and visible in menu bar
        let summary = AggregatedQuotaSummary.compute(from: snapshots)
        #expect(summary.activeAgentCount == 1)
        #expect(summary.overallSeverity == .healthy)
        #expect(MenuBarIconRenderer.describe(summary: summary, style: .allAgents).displayedAgentCount == 1)
    }

    @Test("Signed-out Antigravity CLI reports inactive rather than error")
    func signedOutAgyIsInactive() async {
        let mock = MockCommandRunner(
            installedTools: ["agy"],
            commandResponses: [
                "agy usage --json": CommandResult(stdout: "Please run agy login first", stderr: "", exitCode: 1),
                "agy login --status": CommandResult(stdout: "Not signed in.", stderr: "", exitCode: 1)
            ]
        )
        let provider = AntigravityProvider(runner: mock, onboardingFilePath: "/nonexistent/onboarding.json")
        let snap = await provider.fetchSnapshot()
        if case .inactive = snap.status {
            // Expected
        } else {
            Issue.record("Expected .inactive for signed-out agy, got \(snap.status)")
        }
    }

    @Test("Detects Antigravity.app and ChatGPT.app when CLIs are missing (io.local scenario)")
    func detectsCompanionDesktopAppsWhenCLIMissing() async {
        let mock = MockCommandRunner(
            installedTools: [],
            installedDesktopApps: ["Antigravity.app", "ChatGPT.app"]
        )
        let aggregator = QuotaAggregator(providers: [
            AntigravityProvider(runner: mock, onboardingFilePath: "/nonexistent/onboarding.json"),
            CodexProvider(runner: mock),
            ClaudeProvider(runner: mock)
        ])

        let snapshots = await aggregator.fetchAll()
        #expect(snapshots[0].status == .cliMissing(detectedApp: "Antigravity.app"))
        #expect(snapshots[1].status == .cliMissing(detectedApp: "ChatGPT.app"))
        #expect(snapshots[2].status == .notInstalled)

        // Desktop-app-only states must never appear in menu bar or trigger <=10% alerts
        let summary = AggregatedQuotaSummary.compute(from: snapshots)
        #expect(summary.activeAgentCount == 0)
        #expect(summary.overallSeverity == .healthy)
        #expect(MenuBarIconRenderer.describe(summary: summary, style: .allAgents).displayedAgentCount == 0)

        let tooltip = QuotaFormatting.menuBarTooltip(snapshots: snapshots, summary: summary, lastUpdated: Date())
        #expect(tooltip.contains("Antigravity.app found"))
        #expect(tooltip.contains("ChatGPT.app found"))
    }
}
