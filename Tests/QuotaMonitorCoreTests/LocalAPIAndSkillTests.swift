import Foundation
import Testing
@testable import QuotaMonitorCore

@Suite("Local Quota API & agent-quotas Skill")
struct LocalAPIAndSkillTests {
    private func sampleSnapshots(now: Date) -> [AgentQuotaSnapshot] {
        [
            AgentQuotaSnapshot(
                agent: .antigravity,
                status: .active,
                account: AccountInfo(email: "alex.dev@example.com", accountType: "Google OAuth", planBadge: "Google AI"),
                groups: [
                    QuotaGroup(
                        id: "gemini",
                        name: "Gemini Models",
                        buckets: [
                            QuotaBucket(id: "g-5h", title: "5h Limit", windowKind: .shortTerm, remainingFraction: 0.72, resetAt: now.addingTimeInterval(3600)),
                            QuotaBucket(id: "g-7d", title: "Weekly Limit", windowKind: .weekly, remainingFraction: 0.91, resetAt: now.addingTimeInterval(86400))
                        ]
                    )
                ]
            ),
            AgentQuotaSnapshot(
                agent: .codex,
                status: .active,
                account: AccountInfo(email: "builder@example.dev", accountType: "ChatGPT", planBadge: "Plus", detailNote: "GPT-6-Luna (reasoning high)"),
                groups: [
                    QuotaGroup(
                        id: "codex",
                        name: "Codex Usage",
                        buckets: [
                            QuotaBucket(id: "c-5h", title: "5h Limit", windowKind: .shortTerm, windowDurationMinutes: 300, remainingFraction: 0.84, resetAt: now.addingTimeInterval(7200)),
                            QuotaBucket(id: "c-7d", title: "Weekly Limit", windowKind: .weekly, windowDurationMinutes: 10080, remainingFraction: 0.92, resetAt: now.addingTimeInterval(172800))
                        ]
                    )
                ],
                bonusBadge: "1 free reset credit",
                bonusInfo: BonusCreditInfo(
                    label: "1 free reset credit",
                    title: "Full reset (Weekly + 5 hr)",
                    summary: "Instantly restores your 5h and Weekly Codex limits back to 100%.",
                    howToUse: "Run /usage in Codex CLI → Redeem reset.",
                    expiresAt: now.addingTimeInterval(86400 * 5),
                    actionURL: URL(string: "https://chatgpt.com/codex/settings/usage"),
                    actionLabel: "Open Usage Settings"
                )
            ),
            AgentQuotaSnapshot(agent: .claude, status: .inactive(reason: "No active account"))
        ]
    }

    @Test("QuotaAPIRouter serves health, all agents, aliases, and 404 for unknown agent")
    func routerEndpointsAndAliases() throws {
        let now = Date(timeIntervalSince1970: 1_767_000_000)
        let snaps = sampleSnapshots(now: now)
        let decoder = JSONDecoder()

        // /health
        let healthResp = QuotaAPIRouter.handle(
            path: "/health",
            snapshots: snaps,
            version: "0.5.0",
            port: 47821,
            lastUpdated: now,
            nextUpdateAt: now.addingTimeInterval(180)
        )
        #expect(healthResp.statusCode == 200)
        let health = try decoder.decode(QuotaAPIHealthResponse.self, from: healthResp.body)
        #expect(health.ok == true)
        #expect(health.port == 47821)
        #expect(health.version == "0.5.0")

        // /quotas
        let allResp = QuotaAPIRouter.handle(
            path: "/quotas",
            snapshots: snaps,
            version: "0.5.0",
            port: 47821,
            lastUpdated: now,
            nextUpdateAt: now.addingTimeInterval(180)
        )
        #expect(allResp.statusCode == 200)
        let all = try decoder.decode(QuotaAPIAllResponse.self, from: allResp.body)
        #expect(all.agents.count == 3)

        // /quotas/agy & /quotas/antigravity resolve to Antigravity
        for alias in ["agy", "antigravity", "AGY"] {
            let resp = QuotaAPIRouter.handle(
                path: "/quotas/\(alias)",
                snapshots: snaps,
                version: "0.5.0",
                port: 47821,
                lastUpdated: now,
                nextUpdateAt: nil
            )
            #expect(resp.statusCode == 200)
            let payload = try decoder.decode(QuotaAPIAgentPayload.self, from: resp.body)
            #expect(payload.agent == "antigravity")
            #expect(payload.lowestShortTermPercent == 72.0)
            #expect(payload.lowestWeeklyPercent == 91.0)
        }

        // /quotas/codex
        let codexResp = QuotaAPIRouter.handle(
            path: "/quotas/codex",
            snapshots: snaps,
            version: "0.5.0",
            port: 47821,
            lastUpdated: now,
            nextUpdateAt: nil
        )
        #expect(codexResp.statusCode == 200)
        let codex = try decoder.decode(QuotaAPIAgentPayload.self, from: codexResp.body)
        #expect(codex.agent == "codex")
        #expect(codex.bonusCredit == "1 free reset credit")
        #expect(codex.bonusInfo?.title == "Full reset (Weekly + 5 hr)")
        #expect(codex.bonusInfo?.actionURL == "https://chatgpt.com/codex/settings/usage")
        #expect(codex.account?.detailNote == "GPT-6-Luna (reasoning high)")
        #expect(codex.groups[0].buckets[0].windowDurationMinutes == 300)
        #expect(codex.groups[0].buckets[0].severity == "healthy")
        #expect(codex.groups[0].buckets[0].isDepleted == false)

        // /quotas/unknown -> 404
        let unknown = QuotaAPIRouter.handle(
            path: "/quotas/unknown-agent",
            snapshots: snaps,
            version: "0.5.0",
            port: 47821,
            lastUpdated: now,
            nextUpdateAt: nil
        )
        #expect(unknown.statusCode == 404)
    }

    @Test("AgentSkillInstaller installs single-script skill, detects deletion, and syncs port changes")
    func skillInstallDetectAndPortSync() throws {
        let tempBase = FileManager.default.temporaryDirectory
            .appendingPathComponent("agent-quotas-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempBase) }

        let installer = AgentSkillInstaller(baseDirectory: tempBase)

        // Initially missing
        #expect(installer.status(expectedPort: 47821) == .notInstalled)

        // Install on port 47821
        try installer.installOrUpdate(port: 47821)
        #expect(installer.status(expectedPort: 47821) == .installed(port: 47821))

        // Verify scripts/ contains ONLY ONE script and it is executable
        let scripts = try FileManager.default.contentsOfDirectory(atPath: installer.scriptsDirectory.path)
        #expect(scripts == ["get-quota.sh"])
        #expect(FileManager.default.isExecutableFile(atPath: installer.scriptURL.path))

        // Verify SKILL.md contains required frontmatter
        let skillMD = try String(contentsOf: installer.skillMarkdownURL, encoding: .utf8)
        #expect(skillMD.contains("name: agent-quotas"))
        #expect(skillMD.contains("get-quota.sh codex"))

        // Verify changing expected port reports out of sync
        #expect(installer.status(expectedPort: 48999) == .portOutOfSync(configuredPort: 47821, expectedPort: 48999))

        // Preserve extra user config lines when updating port
        let customConfig = "HOST=127.0.0.1\nPORT=47821\nCUSTOM_NOTE=keep_me\n"
        try customConfig.write(to: installer.configFileURL, atomically: true, encoding: .utf8)

        let updated = try installer.updatePortConfig(port: 48999)
        #expect(updated == true)
        #expect(installer.status(expectedPort: 48999) == .installed(port: 48999))
        let configAfter = try String(contentsOf: installer.configFileURL, encoding: .utf8)
        #expect(configAfter.contains("PORT=48999"))
        #expect(configAfter.contains("CUSTOM_NOTE=keep_me"))

        // Deleting skill directory detects missing again
        try FileManager.default.removeItem(at: installer.skillDirectory)
        #expect(installer.status(expectedPort: 48999) == .notInstalled)
    }
}
