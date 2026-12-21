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
                    self?.updateStatusItem()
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

        // Refresh relative "Updated Xm ago" tooltip text & prune 15m-expired Ready capsules every 30s
        tooltipTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.store.pruneExpiredReadyNotifications()
                self?.updateTooltipOnly()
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

    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }

        let isDark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let image = MenuBarIconRenderer.render(
            summary: store.summary,
            style: store.menuBarDisplayStyle,
            isDarkMenuBar: isDark
        )
        button.image = image
        button.toolTip = buildTooltip()
    }

    private func updateTooltipOnly() {
        statusItem?.button?.toolTip = buildTooltip()
    }

    private func buildTooltip() -> String {
        QuotaFormatting.menuBarTooltip(
            snapshots: store.visibleSnapshots,
            summary: store.summary,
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
