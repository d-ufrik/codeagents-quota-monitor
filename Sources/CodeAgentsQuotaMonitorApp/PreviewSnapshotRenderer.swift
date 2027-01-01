import AppKit
import QuotaMonitorCore
import SwiftUI

/// Renders Retina 2x PNG previews of the SwiftUI popover and multi-agent menu bar icon states.
/// Supports both `--render-previews` (live local agent data) and `--render-docs-assets`
/// (anonymized open-source demo data safe for public GitHub READMEs).
@MainActor
enum PreviewSnapshotRenderer {
    static func renderSanitizedDocsAssets(to outputDirectory: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)

        let now = Date()
        let demoSnapshots = makeSanitizedDemoSnapshots(now: now)
        let aggregator = QuotaAggregator(providers: [])

        // 1. Hero Dark Popover (matches real layout with anonymized demo emails)
        let normalStore = QuotaStore(aggregator: aggregator, startPolling: false)
        normalStore.liveSnapshots = demoSnapshots
        normalStore.lastUpdated = now
        normalStore.nextUpdateAt = now.addingTimeInterval(180)
        normalStore.showInactiveAgents = true
        normalStore.simulationMode = .off

        renderView(
            framedPopover(store: normalStore, colorScheme: .dark, now: now),
            to: "\(outputDirectory)/popover-overview.png"
        )
        renderView(
            framedPopover(store: normalStore, colorScheme: .dark, now: now, expandBonusInfo: true),
            to: "\(outputDirectory)/popover-bonus-info.png"
        )

        // 2. Light Mode Popover
        renderView(
            framedPopover(store: normalStore, colorScheme: .light, now: now),
            to: "\(outputDirectory)/popover-light.png"
        )

        // 3. Critical <=10% Alert Popover
        let alertStore = QuotaStore(aggregator: aggregator, startPolling: false)
        alertStore.liveSnapshots = demoSnapshots
        alertStore.lastUpdated = now
        alertStore.showInactiveAgents = true
        alertStore.simulationMode = .lowShortTerm

        // 4. Depleted 0% Popover (live multi-agent bars stay active!)
        let depletedStore = QuotaStore(aggregator: aggregator, startPolling: false)
        depletedStore.liveSnapshots = demoSnapshots
        depletedStore.lastUpdated = now
        depletedStore.showInactiveAgents = false
        depletedStore.simulationMode = .depletedZero

        // 5. Ready Again Popover (green capsule notification!)
        let readyStore = QuotaStore(aggregator: aggregator, startPolling: false)
        readyStore.liveSnapshots = demoSnapshots
        readyStore.lastUpdated = now
        readyStore.showInactiveAgents = false
        readyStore.simulationMode = .readyAgain

        // 6. Surprise Early Reset Popover (provider granted full reset before expiration!)
        let earlyResetStore = QuotaStore(aggregator: aggregator, startPolling: false)
        earlyResetStore.liveSnapshots = demoSnapshots
        earlyResetStore.lastUpdated = now
        earlyResetStore.nextUpdateAt = now.addingTimeInterval(180)
        earlyResetStore.showInactiveAgents = false
        earlyResetStore.simulationMode = .off
        earlyResetStore.readyNotifications = [
            QuotaReadyItem(
                id: "codex-Codex Usage-codex-primary",
                agent: .codex,
                accountBadge: "Plus",
                groupName: "Codex Usage",
                windowKind: .shortTerm,
                remainingFraction: 1.0,
                readyAt: now,
                isEarlyReset: true,
                previousFraction: 0.34
            )
        ]

        renderView(
            framedPopover(store: alertStore, colorScheme: .dark, now: now),
            to: "\(outputDirectory)/popover-alert.png"
        )
        renderView(
            framedPopover(store: depletedStore, colorScheme: .dark, now: now),
            to: "\(outputDirectory)/popover-depleted.png"
        )
        renderView(
            framedPopover(store: readyStore, colorScheme: .dark, now: now),
            to: "\(outputDirectory)/popover-ready.png"
        )
        renderView(
            framedPopover(store: earlyResetStore, colorScheme: .dark, now: now),
            to: "\(outputDirectory)/popover-early-reset.png"
        )

        // 7. One-time Skill Install Prompt & Settings Local API View
        let skillPromptStore = QuotaStore(aggregator: aggregator, startPolling: false)
        skillPromptStore.liveSnapshots = demoSnapshots
        skillPromptStore.lastUpdated = now
        skillPromptStore.nextUpdateAt = now.addingTimeInterval(180)
        skillPromptStore.showInactiveAgents = false
        skillPromptStore.forceShowSkillPromptForPreview = true
        skillPromptStore.localAPIState = .running(port: LocalQuotaAPIServer.defaultPort)
        skillPromptStore.skillStatus = .installed(port: LocalQuotaAPIServer.defaultPort)

        renderView(
            framedPopover(store: skillPromptStore, colorScheme: .dark, now: now),
            to: "\(outputDirectory)/popover-skill-prompt.png"
        )

        // 7. Multi-Agent Menu Bar Icon State Showcase
        renderView(
            menuBarIconShowcase(
                healthySummary: normalStore.summary,
                depletedSummary: depletedStore.summary,
                alert5hSummary: alertStore.summary,
                readySummary: readyStore.summary,
                earlyResetSummary: earlyResetStore.summary
            ),
            to: "\(outputDirectory)/menubar-states.png"
        )

        print("Saved sanitized documentation assets to \(outputDirectory)")
    }

    static func renderLive(to outputDirectory: String) async {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)

        let aggregator = QuotaAggregator()
        let liveSnapshots = await aggregator.fetchAll()
        let now = Date()

        let liveStore = QuotaStore(aggregator: aggregator, startPolling: false)
        liveStore.liveSnapshots = liveSnapshots
        liveStore.lastUpdated = now
        liveStore.showInactiveAgents = false
        liveStore.simulationMode = .off

        let alert5hStore = QuotaStore(aggregator: aggregator, startPolling: false)
        alert5hStore.liveSnapshots = liveSnapshots
        alert5hStore.lastUpdated = now
        alert5hStore.showInactiveAgents = true
        alert5hStore.simulationMode = .lowShortTerm

        let depletedStore = QuotaStore(aggregator: aggregator, startPolling: false)
        depletedStore.liveSnapshots = liveSnapshots
        depletedStore.lastUpdated = now
        depletedStore.showInactiveAgents = false
        depletedStore.simulationMode = .depletedZero

        let readyStore = QuotaStore(aggregator: aggregator, startPolling: false)
        readyStore.liveSnapshots = liveSnapshots
        readyStore.lastUpdated = now
        readyStore.showInactiveAgents = false
        readyStore.simulationMode = .readyAgain

        renderView(
            framedPopover(store: liveStore, colorScheme: .dark, now: now),
            to: "\(outputDirectory)/live_popover_dark.png"
        )
        renderView(
            menuBarIconShowcase(
                healthySummary: liveStore.summary,
                depletedSummary: depletedStore.summary,
                alert5hSummary: alert5hStore.summary,
                readySummary: readyStore.summary
            ),
            to: "\(outputDirectory)/live_menubar_states.png"
        )

        print("Saved live verification previews to \(outputDirectory)")
    }

    private static func makeSanitizedDemoSnapshots(now: Date) -> [AgentQuotaSnapshot] {
        let agy = AgentQuotaSnapshot(
            agent: .antigravity,
            status: .active,
            account: AccountInfo(
                email: "alex.dev@example.com",
                accountType: "Google OAuth",
                planBadge: "Google AI"
            ),
            groups: [
                QuotaGroup(
                    id: "gemini-models",
                    name: "Gemini Models",
                    subtitle: "Gemini Neon, Gemini Carbon, Gemini Helium, Gemini Hydrogen, Orchestrator",
                    buckets: [
                        QuotaBucket(
                            id: "gemini-5h",
                            title: "Five Hour Limit Remaining",
                            windowKind: .shortTerm,
                            windowDurationMinutes: 300,
                            remainingFraction: 0.45,
                            resetAt: now.addingTimeInterval(22 * 60)
                        ),
                        QuotaBucket(
                            id: "gemini-weekly",
                            title: "Weekly Limit Remaining",
                            windowKind: .weekly,
                            windowDurationMinutes: 10080,
                            remainingFraction: 0.84,
                            resetAt: now.addingTimeInterval((6 * 24 + 1) * 3600)
                        )
                    ]
                ),
                QuotaGroup(
                    id: "claude-and-gpt-models",
                    name: "Claude and GPT models",
                    subtitle: "Claude Opus 5.5, Claude Sonnet 5.5",
                    buckets: [
                        QuotaBucket(
                            id: "3p-5h",
                            title: "Five Hour Limit Remaining",
                            windowKind: .shortTerm,
                            windowDurationMinutes: 300,
                            remainingFraction: 1.0,
                            statusText: "Quota available"
                        ),
                        QuotaBucket(
                            id: "3p-weekly",
                            title: "Weekly Limit Remaining",
                            windowKind: .weekly,
                            windowDurationMinutes: 10080,
                            remainingFraction: 1.0,
                            statusText: "Quota available"
                        )
                    ]
                )
            ],
            fetchedAt: now
        )

        let codex = AgentQuotaSnapshot(
            agent: .codex,
            status: .active,
            account: AccountInfo(
                email: "builder@example.dev",
                accountType: "ChatGPT",
                planBadge: "Plus",
                detailNote: "GPT-6-Luna (reasoning high)"
            ),
            groups: [
                QuotaGroup(
                    id: "codex",
                    name: "Codex Usage",
                    buckets: [
                        QuotaBucket(
                            id: "codex-primary",
                            title: "5h Limit",
                            windowKind: .shortTerm,
                            windowDurationMinutes: 300,
                            remainingFraction: 0.96,
                            resetAt: now.addingTimeInterval(4 * 3600 + 35 * 60)
                        ),
                        QuotaBucket(
                            id: "codex-secondary",
                            title: "Weekly Limit",
                            windowKind: .weekly,
                            windowDurationMinutes: 10080,
                            remainingFraction: 0.92,
                            resetAt: now.addingTimeInterval((5 * 24 + 6) * 3600)
                        )
                    ]
                )
            ],
            bonusBadge: "1 free reset credit",
            bonusInfo: BonusCreditInfo(
                label: "1 free reset credit",
                title: "Full reset (Weekly + 5 hr)",
                summary: "Instantly restores your 5h and Weekly Codex limits back to 100% when you hit a cap.",
                howToUse: "Run /usage in Codex CLI → Redeem reset, or redeem in Codex Usage settings.",
                expiresAt: now.addingTimeInterval(5 * 24 * 3600),
                actionURL: URL(string: "https://chatgpt.com/codex/settings/usage"),
                actionLabel: "Open Usage Settings"
            ),
            fetchedAt: now
        )

        let claude = AgentQuotaSnapshot(
            agent: .claude,
            status: .inactive(reason: "No active account"),
            account: AccountInfo(
                email: nil,
                accountType: "Anthropic",
                planBadge: "Not Signed In"
            ),
            fetchedAt: now
        )

        return [agy, codex, claude]
    }

    private static func framedPopover(
        store: QuotaStore,
        colorScheme: ColorScheme,
        now: Date,
        expandBonusInfo: Bool = false,
        showSettings: Bool = false
    ) -> some View {
        let bg = colorScheme == .dark
            ? Color(red: 0.12, green: 0.13, blue: 0.15)
            : Color(red: 0.96, green: 0.96, blue: 0.97)
        let outerBg = colorScheme == .dark
            ? Color(red: 0.07, green: 0.08, blue: 0.09)
            : Color(red: 0.87, green: 0.89, blue: 0.92)

        return QuotaPopoverView(
            store: store,
            fixedNow: now,
            expandBonusInfoForPreview: expandBonusInfo,
            showSettingsInitially: showSettings
        )
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.12), lineWidth: 1)
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.16), radius: 14, y: 6)
            .padding(20)
            .background(outerBg)
            .environment(\.colorScheme, colorScheme)
    }

    private static func menuBarIconShowcase(
        healthySummary: AggregatedQuotaSummary,
        depletedSummary: AggregatedQuotaSummary,
        alert5hSummary: AggregatedQuotaSummary,
        readySummary: AggregatedQuotaSummary,
        earlyResetSummary: AggregatedQuotaSummary? = nil
    ) -> some View {
        var states: [(title: String, subtitle: String, summary: AggregatedQuotaSummary, style: MenuBarDisplayStyle)] = [
            ("Single Icon · Healthy", "One compact glyph (Top=5h, Bottom=7d · agent columns)", healthySummary, .singleIcon),
            ("Single Icon · 0% Depleted", "Depleted cell turns empty red; other agents stay live", depletedSummary, .singleIcon),
            ("Per-Agent · Healthy", "Active agents only (A & C; inactive omitted)", healthySummary, .allAgents),
            ("Per-Agent · 0% Depleted", "Live A & C 7d bars stay visible beside empty red 5h bar", depletedSummary, .allAgents),
            ("Critical Alert (1–10%)", "Dismissible red capsule · Agent + window + %", alert5hSummary, .singleIcon),
            ("Ready Again (Reset)", "Emerald green capsule when watched quota resets", readySummary, .allAgents)
        ]
        if let earlyResetSummary {
            states.append(("Surprise Early Reset", "Teal sparkle capsule · provider reset before expiry", earlyResetSummary, .allAgents))
        }

        return VStack(alignment: .leading, spacing: 12) {
            Text("codeagents-quota-monitor — Menu Bar Icon Modes & Alert States")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)

            ForEach(Array(states.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(item.subtitle)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .frame(width: 245, alignment: .leading)

                    HStack(spacing: 8) {
                        Image(nsImage: MenuBarIconRenderer.render(
                            summary: item.summary,
                            style: item.style,
                            isDarkMenuBar: true,
                            forceNonTemplateColor: true
                        ))
                        Image(systemName: "wifi")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.85))
                        Text("16:20")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                            .fixedSize()
                    }
                    .padding(.horizontal, 12)
                    .frame(minWidth: 196, maxWidth: 196, minHeight: 28, maxHeight: 28, alignment: .trailing)
                    .background(Color(red: 0.14, green: 0.15, blue: 0.18), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.12), lineWidth: 1))

                    HStack(spacing: 8) {
                        Image(nsImage: MenuBarIconRenderer.render(
                            summary: item.summary,
                            style: item.style,
                            isDarkMenuBar: false,
                            forceNonTemplateColor: true
                        ))
                        Image(systemName: "wifi")
                            .font(.system(size: 11))
                            .foregroundStyle(.black.opacity(0.82))
                        Text("16:20")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.black.opacity(0.88))
                            .fixedSize()
                    }
                    .padding(.horizontal, 12)
                    .frame(minWidth: 196, maxWidth: 196, minHeight: 28, maxHeight: 28, alignment: .trailing)
                    .background(Color(red: 0.91, green: 0.92, blue: 0.94), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black.opacity(0.12), lineWidth: 1))
                }
            }
        }
        .padding(18)
        .background(Color(red: 0.08, green: 0.09, blue: 0.11))
        .environment(\.colorScheme, .dark)
    }

    private static func renderView<V: View>(_ view: V, to path: String) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else {
            fputs("Failed to render \(path)\n", stderr)
            return
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            fputs("Failed to encode PNG for \(path)\n", stderr)
            return
        }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}
