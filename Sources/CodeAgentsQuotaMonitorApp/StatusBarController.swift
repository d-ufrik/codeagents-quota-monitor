import AppKit
import Observation
import QuotaMonitorCore
import SwiftUI

/// Owns the macOS `NSStatusItem` (for guaranteed native hover tooltips and pixel-exact Retina icons)
/// and presents the SwiftUI `QuotaPopoverView` inside a transient `NSPopover`.
@MainActor
final class StatusBarController: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let store = QuotaStore()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var appearanceObservation: NSKeyValueObservation?
    private var tooltipTimer: Timer?

    private struct IconRenderKey: Equatable {
        let modeDescription: String
        let isDarkMenuBar: Bool
        let style: MenuBarDisplayStyle
        let shortFractions: [Int?]
        let weeklyFractions: [Int?]
        let shortDepleted: [Bool]
        let weeklyDepleted: [Bool]
    }

    private var lastIconKey: IconRenderKey?
    private var lastTooltip: String?
    private var lastIsDarkMenuBar: Bool?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.statusItem = item

        if let button = item.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])

            appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, let btn = self.statusItem?.button else { return }
                    let isDark = btn.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    guard isDark != self.lastIsDarkMenuBar else { return }
                    self.updateStatusItem()
                }
            }
        }

        let hosting = NSHostingController(rootView: QuotaPopoverView(store: store))
        hosting.sizingOptions = .preferredContentSize

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.delegate = self
        pop.contentViewController = hosting
        self.popover = pop

        // Prune 15m-expired Ready capsules every 60s and update tooltip only if text changed.
        tooltipTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.store.pruneExpiredReadyNotifications()
                self.updateTooltipOnly()
            }
        }

        startObservingStore()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tooltipTimer?.invalidate()
        appearanceObservation?.invalidate()
    }

    private func startObservingStore() {
        withObservationTracking {
            _ = store.displayedSnapshots
            _ = store.summary
            _ = store.menuBarDisplayStyle
            _ = store.showInactiveAgents
            _ = store.criticalThresholdPercent
            _ = store.dismissedAlertIDs
            _ = store.readyNotifications
            _ = store.watchedForReadyIDs
            _ = store.lastUpdated
            updateStatusItem()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.startObservingStore()
            }
        }
    }

    private func makeIconKey(summary: AggregatedQuotaSummary, style: MenuBarDisplayStyle, isDark: Bool) -> IconRenderKey {
        let metrics = MenuBarIconRenderer.describe(summary: summary, style: style)
        let active = summary.agentStats.filter(\.isActive)
        return IconRenderKey(
            modeDescription: metrics.modeDescription,
            isDarkMenuBar: isDark,
            style: style,
            shortFractions: active.map { $0.shortTermFraction.map { Int(($0 * 100.0).rounded()) } },
            weeklyFractions: active.map { $0.weeklyFraction.map { Int(($0 * 100.0).rounded()) } },
            shortDepleted: active.map(\.shortTermDepleted),
            weeklyDepleted: active.map(\.weeklyDepleted)
        )
    }

    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }

        let isDark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        lastIsDarkMenuBar = isDark

        let currentSummary = store.summary
        let style = store.menuBarDisplayStyle
        let key = makeIconKey(summary: currentSummary, style: style, isDark: isDark)

        // Never reassign button.image unless the visual icon state actually changed;
        // redundant assignments trigger macOS NSStatusItem replicant snapshot redraws.
        if key != lastIconKey {
            lastIconKey = key
            let image = MenuBarIconRenderer.render(
                summary: currentSummary,
                style: style,
                isDarkMenuBar: isDark
            )
            button.image = image
        }

        updateTooltipOnly()
    }

    private func updateTooltipOnly() {
        guard let button = statusItem?.button else { return }
        let nextTooltip = buildTooltip()
        if nextTooltip != lastTooltip {
            lastTooltip = nextTooltip
            button.toolTip = nextTooltip
        }
    }

    private func buildTooltip() -> String {
        QuotaFormatting.menuBarTooltip(
            snapshots: store.visibleSnapshots,
            summary: store.summary,
            menuBarDisplayStyle: store.menuBarDisplayStyle,
            criticalThresholdPercent: store.criticalThresholdPercent,
            lastUpdated: store.lastUpdated
        )
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button, let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            // Clicking the Ready capsule once immediately returns the menu bar icon to normal live bars
            store.acknowledgeReadyCapsuleOnClick()
            updateStatusItem()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            NSApp.activate(ignoringOtherApps: false)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        store.clearAcknowledgedReadyNotifications()
    }
}
