import AppKit
import CoreGraphics
import Foundation

/// Renders crisp Retina macOS menu bar icons in two user-selectable layouts:
/// 1. `singleIcon`: One compact 3×2 matrix icon (left = 5h, right = 7d; rows = Antigravity, Codex, Claude)
///    conveying all agents and both timeframes in the footprint of a single menu bar icon.
/// 2. `allAgents`: Expanded per-agent columns (`A`, `C`, `L`) with labeled `5h` and `7d` bars side-by-side.
///
/// In both modes, any active quota dropping to <= 10% transforms the icon into a vivid red alert capsule.
public enum MenuBarIconRenderer {
    public struct RenderMetrics: Equatable, Sendable {
        public let width: CGFloat
        public let height: CGFloat
        public let isTemplate: Bool
        public let displayedAgentCount: Int
        public let modeDescription: String
    }

    /// Computes metadata describing the rendered icon state (used by unit tests).
    /// Inactive accounts are never rendered in the menu bar.
    public static func describe(
        summary: AggregatedQuotaSummary,
        style: MenuBarDisplayStyle = .allAgents
    ) -> RenderMetrics {
        let stats = activeStats(from: summary)

        switch summary.overallSeverity {
        case .critical:
            let text = criticalLabelText(for: summary)
            let estWidth = max(78, CGFloat(text.count) * 6.8 + 26)
            return RenderMetrics(
                width: estWidth,
                height: 18,
                isTemplate: false,
                displayedAgentCount: stats.count,
                modeDescription: "critical-alert:\(text)"
            )
        case .warning:
            switch style {
            case .singleIcon:
                return RenderMetrics(
                    width: 35,
                    height: 18,
                    isTemplate: false,
                    displayedAgentCount: stats.count,
                    modeDescription: "single-icon-warning:\(stats.count)"
                )
            case .allAgents:
                let w = allAgentsWidth(agentCount: max(1, stats.count), hasWarningDot: true)
                return RenderMetrics(
                    width: w,
                    height: 18,
                    isTemplate: false,
                    displayedAgentCount: stats.count,
                    modeDescription: "all-agents-warning:\(stats.count)"
                )
            }
        case .healthy:
            if stats.isEmpty {
                return RenderMetrics(
                    width: 22,
                    height: 18,
                    isTemplate: true,
                    displayedAgentCount: 0,
                    modeDescription: "no-active-agents"
                )
            }
            switch style {
            case .singleIcon:
                return RenderMetrics(
                    width: 30,
                    height: 18,
                    isTemplate: true,
                    displayedAgentCount: stats.count,
                    modeDescription: "single-icon-healthy:\(stats.count)"
                )
            case .allAgents:
                let w = allAgentsWidth(agentCount: stats.count, hasWarningDot: false)
                return RenderMetrics(
                    width: w,
                    height: 18,
                    isTemplate: true,
                    displayedAgentCount: stats.count,
                    modeDescription: "all-agents-healthy:\(stats.count)"
                )
            }
        }
    }

    public static func criticalLabelText(for summary: AggregatedQuotaSummary) -> String {
        guard let primary = summary.primaryCriticalAlert else {
            return "LOW ≤10%"
        }
        let pct = Int((primary.bucket.remainingFraction * 100.0).rounded())
        let extra = summary.criticalAlerts.count > 1 ? " +\(summary.criticalAlerts.count - 1)" : ""
        return "\(primary.agent.shortCode) \(primary.bucket.windowKind.shortBadge) \(pct)%\(extra)"
    }

    /// Renders an `NSImage` ready for `MenuBarExtra` / `NSStatusItem`.
    /// Only active accounts are displayed; inactive/signed-out agents are omitted.
    public static func render(
        summary: AggregatedQuotaSummary,
        style: MenuBarDisplayStyle = .allAgents,
        isDarkMenuBar: Bool = true,
        forceNonTemplateColor: Bool = false
    ) -> NSImage {
        if summary.overallSeverity == .critical {
            return renderCriticalAlertPill(summary: summary)
        }

        let stats = activeStats(from: summary)
        if stats.isEmpty {
            return renderIdleNoAccountIcon(
                isTemplate: !forceNonTemplateColor,
                isDarkMenuBar: isDarkMenuBar
            )
        }

        let isWarning = summary.overallSeverity == .warning
        let isTemplate = !isWarning && !forceNonTemplateColor

        switch style {
        case .singleIcon:
            return renderSingleUnifiedIcon(
                stats: stats,
                isWarning: isWarning,
                isTemplate: isTemplate,
                isDarkMenuBar: isDarkMenuBar
            )
        case .allAgents:
            return renderAllAgentsMultiBarIcon(
                stats: stats,
                isWarning: isWarning,
                isTemplate: isTemplate,
                isDarkMenuBar: isDarkMenuBar
            )
        }
    }

    private static func activeStats(from summary: AggregatedQuotaSummary) -> [AgentMenuBarStat] {
        summary.agentStats.filter(\.isActive)
    }

    /// Minimal neutral icon shown only while fetching initially or when zero local agents are signed in.
    private static func renderIdleNoAccountIcon(
        isTemplate: Bool,
        isDarkMenuBar: Bool
    ) -> NSImage {
        let size = NSSize(width: 22, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            let color: NSColor = isTemplate
                ? .black
                : (isDarkMenuBar ? NSColor(white: 0.92, alpha: 0.7) : NSColor(white: 0.2, alpha: 0.7))
            let rect = CGRect(x: 2.0, y: 2.0, width: 18.0, height: 14.0)
            let path = CGPath(roundedRect: rect, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
            ctx.setStrokeColor(color.withAlphaComponent(0.75).cgColor)
            ctx.setLineWidth(1.1)
            ctx.addPath(path)
            ctx.strokePath()

            // Simple horizontal dash indicating no active quota yet
            ctx.setFillColor(color.withAlphaComponent(0.6).cgColor)
            ctx.fill(CGRect(x: 7.0, y: 8.25, width: 8.0, height: 1.5))
            return true
        }
        image.isTemplate = isTemplate
        return image
    }

    // MARK: - Mode 1: Single Unified 3×2 Matrix Icon (One Icon, All Agents + 5h/7d)
    // Left half = 5h / Daily, Right half = Weekly (7d)
    // Rows (top to bottom) = Antigravity, Codex, Claude

    private static func renderSingleUnifiedIcon(
        stats: [AgentMenuBarStat],
        isWarning: Bool,
        isTemplate: Bool,
        isDarkMenuBar: Bool
    ) -> NSImage {
        let boxWidth: CGFloat = 29.0
        let width: CGFloat = isWarning ? 35.0 : 30.0
        let height: CGFloat = 18.0
        let size = NSSize(width: width, height: height)

        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let baseColor: NSColor
            if isTemplate {
                baseColor = .black
            } else {
                baseColor = isDarkMenuBar
                    ? NSColor(white: 0.96, alpha: 0.95)
                    : NSColor(white: 0.12, alpha: 0.92)
            }
            let amberColor = isDarkMenuBar
                ? NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.04, alpha: 1.0)
                : NSColor(calibratedRed: 0.82, green: 0.44, blue: 0.02, alpha: 1.0)

            // Outer rounded frame (battery-sized container)
            let frameRect = CGRect(x: 0.5, y: 1.0, width: boxWidth, height: 16.0)
            let framePath = CGPath(roundedRect: frameRect, cornerWidth: 3.6, cornerHeight: 3.6, transform: nil)
            ctx.setStrokeColor(baseColor.withAlphaComponent(0.78).cgColor)
            ctx.setLineWidth(1.0)
            ctx.addPath(framePath)
            ctx.strokePath()

            // Vertical center divider separating Left (5h) and Right (7d)
            let midX = frameRect.midX
            ctx.setStrokeColor(baseColor.withAlphaComponent(0.32).cgColor)
            ctx.setLineWidth(0.75)
            ctx.move(to: CGPoint(x: midX, y: frameRect.minY + 2.2))
            ctx.addLine(to: CGPoint(x: midX, y: frameRect.maxY - 2.2))
            ctx.strokePath()

            let displayRows = Array(stats.prefix(3))
            let rowCount = max(1, displayRows.count)
            let innerPaddingY: CGFloat = 2.5
            let gapY: CGFloat = rowCount == 3 ? 1.5 : 2.2
            let availableH = frameRect.height - innerPaddingY * 2.0 - gapY * CGFloat(rowCount - 1)
            let barH = min(4.2, max(2.4, availableH / CGFloat(rowCount)))

            let colPaddingX: CGFloat = 2.2
            let halfInnerW = (frameRect.width / 2.0) - colPaddingX - 1.2
            let leftColX = frameRect.minX + colPaddingX
            let rightColX = midX + 1.2

            func drawCell(x: CGFloat, y: CGFloat, fraction: Double?, isActive: Bool, isWarn: Bool) {
                let trackRect = CGRect(x: x, y: y, width: halfInnerW, height: barH)
                let radius = barH / 2.0
                let trackPath = CGPath(roundedRect: trackRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

                if !isActive {
                    // Inactive agent slot: faint hairline groove so all 3 rows stay readable without looking depleted
                    ctx.setFillColor(baseColor.withAlphaComponent(0.14).cgColor)
                    ctx.addPath(trackPath)
                    ctx.fillPath()
                    return
                }

                let cellColor = isWarn ? amberColor : baseColor
                ctx.setFillColor(cellColor.withAlphaComponent(isWarn ? 0.28 : 0.20).cgColor)
                ctx.addPath(trackPath)
                ctx.fillPath()

                if let fraction {
                    let clamped = max(0.10, min(1.0, fraction))
                    let fillW = max(barH, halfInnerW * CGFloat(clamped))
                    let fillRect = CGRect(x: x, y: y, width: fillW, height: barH)
                    let fillPath = CGPath(roundedRect: fillRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
                    ctx.setFillColor(cellColor.cgColor)
                    ctx.addPath(fillPath)
                    ctx.fillPath()
                }
            }

            // Draw rows from top to bottom (row 0 = Antigravity at top, row 1 = Codex middle, row 2 = Claude bottom)
            for (idx, stat) in displayRows.enumerated() {
                let topY = frameRect.maxY - innerPaddingY - barH - CGFloat(idx) * (barH + gapY)
                drawCell(
                    x: leftColX,
                    y: topY,
                    fraction: stat.shortTermFraction,
                    isActive: stat.isActive,
                    isWarn: stat.isActive && stat.shortTermSeverity == .warning
                )
                drawCell(
                    x: rightColX,
                    y: topY,
                    fraction: stat.weeklyFraction,
                    isActive: stat.isActive,
                    isWarn: stat.isActive && stat.weeklySeverity == .warning
                )
            }

            if isWarning {
                let dotRect = CGRect(x: width - 4.4, y: (height - 4.0) / 2.0, width: 4.0, height: 4.0)
                ctx.setFillColor(amberColor.cgColor)
                ctx.fillEllipse(in: dotRect)
            }

            return true
        }

        image.isTemplate = isTemplate
        return image
    }

    // MARK: - Mode 2: All Agents (3) Multi-Stat Menu Bar Icon
    // Layout: [5h / 7d] | A [bar / bar] | C [bar / bar] | L [bar / bar]

    private static let axisWidth: CGFloat = 11.5
    private static let agentClusterWidth: CGFloat = 29.0
    private static let agentClusterGap: CGFloat = 5.5

    private static func allAgentsWidth(agentCount: Int, hasWarningDot: Bool) -> CGFloat {
        let clusters = CGFloat(max(1, agentCount))
        let gaps = CGFloat(max(0, agentCount - 1)) * agentClusterGap
        let trailing: CGFloat = hasWarningDot ? 6.0 : 1.5
        return ceil(axisWidth + 3.0 + clusters * agentClusterWidth + gaps + trailing)
    }

    private static func renderAllAgentsMultiBarIcon(
        stats: [AgentMenuBarStat],
        isWarning: Bool,
        isTemplate: Bool,
        isDarkMenuBar: Bool
    ) -> NSImage {
        let width = allAgentsWidth(agentCount: stats.count, hasWarningDot: isWarning)
        let height: CGFloat = 18.0
        let size = NSSize(width: width, height: height)

        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let baseColor: NSColor
            if isTemplate {
                baseColor = .black
            } else {
                baseColor = isDarkMenuBar
                    ? NSColor(white: 0.96, alpha: 0.95)
                    : NSColor(white: 0.12, alpha: 0.92)
            }
            let amberColor = isDarkMenuBar
                ? NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.04, alpha: 1.0)
                : NSColor(calibratedRed: 0.82, green: 0.44, blue: 0.02, alpha: 1.0)

            let axisFont = NSFont.monospacedSystemFont(ofSize: 6.5, weight: .bold)
            let monogramFont = NSFont.systemFont(ofSize: 8.5, weight: .heavy)

            let anyShortWarn = stats.contains { $0.isActive && $0.shortTermSeverity == .warning }
            let anyWeekWarn = stats.contains { $0.isActive && $0.weeklySeverity == .warning }

            NSAttributedString(string: "5h", attributes: [
                .font: axisFont,
                .foregroundColor: anyShortWarn ? amberColor : baseColor.withAlphaComponent(0.85)
            ]).draw(at: NSPoint(x: 0.5, y: 9.0))

            NSAttributedString(string: "7d", attributes: [
                .font: axisFont,
                .foregroundColor: anyWeekWarn ? amberColor : baseColor.withAlphaComponent(0.85)
            ]).draw(at: NSPoint(x: 0.5, y: 1.2))

            func drawMiniBar(
                x: CGFloat,
                y: CGFloat,
                width: CGFloat,
                fraction: Double?,
                isActive: Bool,
                color: NSColor,
                isWarn: Bool
            ) {
                let trackRect = CGRect(x: x, y: y, width: width, height: 4.8)
                let trackPath = CGPath(roundedRect: trackRect, cornerWidth: 2.0, cornerHeight: 2.0, transform: nil)

                if !isActive {
                    ctx.setStrokeColor(baseColor.withAlphaComponent(0.28).cgColor)
                    ctx.setLineWidth(0.85)
                    ctx.setLineDash(phase: 0, lengths: [2.0, 1.5])
                    ctx.addPath(trackPath)
                    ctx.strokePath()
                    ctx.setLineDash(phase: 0, lengths: [])
                    return
                }

                ctx.setStrokeColor(color.withAlphaComponent(isWarn ? 0.96 : 0.72).cgColor)
                ctx.setLineWidth(1.0)
                ctx.addPath(trackPath)
                ctx.strokePath()

                if let fraction {
                    let clamped = max(0.08, min(1.0, fraction))
                    let innerMax = trackRect.width - 2.2
                    let fillWidth = max(2.0, innerMax * CGFloat(clamped))
                    let fillRect = CGRect(
                        x: trackRect.minX + 1.1,
                        y: trackRect.minY + 1.1,
                        width: fillWidth,
                        height: trackRect.height - 2.2
                    )
                    let fillPath = CGPath(roundedRect: fillRect, cornerWidth: 1.0, cornerHeight: 1.0, transform: nil)
                    ctx.setFillColor(color.cgColor)
                    ctx.addPath(fillPath)
                    ctx.fillPath()
                }
            }

            var cursorX = axisWidth + 3.0
            for (index, stat) in stats.enumerated() {
                if index > 0 {
                    let sepX = cursorX - agentClusterGap / 2.0
                    ctx.setStrokeColor(baseColor.withAlphaComponent(0.26).cgColor)
                    ctx.setLineWidth(0.75)
                    ctx.move(to: CGPoint(x: sepX, y: 3.0))
                    ctx.addLine(to: CGPoint(x: sepX, y: 15.0))
                    ctx.strokePath()
                }

                let agentWarn = stat.isActive && stat.overallSeverity == .warning
                let monogramColor: NSColor
                if !stat.isActive {
                    monogramColor = baseColor.withAlphaComponent(0.36)
                } else if agentWarn {
                    monogramColor = amberColor
                } else {
                    monogramColor = baseColor
                }

                let monoStr = NSAttributedString(
                    string: stat.agent.menuBarMonogram,
                    attributes: [.font: monogramFont, .foregroundColor: monogramColor]
                )
                let monoSize = monoStr.size()
                monoStr.draw(at: NSPoint(x: cursorX, y: (height - monoSize.height) / 2.0 - 0.3))

                let barX = cursorX + 9.5
                let barWidth: CGFloat = 18.5

                let shortWarn = stat.isActive && stat.shortTermSeverity == .warning
                let weekWarn = stat.isActive && stat.weeklySeverity == .warning

                drawMiniBar(
                    x: barX,
                    y: 10.6,
                    width: barWidth,
                    fraction: stat.shortTermFraction,
                    isActive: stat.isActive,
                    color: shortWarn ? amberColor : baseColor,
                    isWarn: shortWarn
                )

                drawMiniBar(
                    x: barX,
                    y: 2.8,
                    width: barWidth,
                    fraction: stat.weeklyFraction,
                    isActive: stat.isActive,
                    color: weekWarn ? amberColor : baseColor,
                    isWarn: weekWarn
                )

                cursorX += agentClusterWidth + agentClusterGap
            }

            if isWarning {
                let dotRect = CGRect(x: width - 4.8, y: (height - 4.0) / 2.0, width: 4.0, height: 4.0)
                ctx.setFillColor(amberColor.cgColor)
                ctx.fillEllipse(in: dotRect)
            }

            return true
        }

        image.isTemplate = isTemplate
        return image
    }

    // MARK: - Critical Alert Capsule Icon (<= 10% Remaining)

    private static func renderCriticalAlertPill(summary: AggregatedQuotaSummary) -> NSImage {
        let label = criticalLabelText(for: summary)
        let font = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        let textStr = NSAttributedString(string: label, attributes: attrs)
        let textSize = textStr.size()

        let leftPadding: CGFloat = 5.5
        let triangleWidth: CGFloat = 10.5
        let spacing: CGFloat = 4.0
        let rightPadding: CGFloat = 6.0
        let width = ceil(leftPadding + triangleWidth + spacing + textSize.width + rightPadding)
        let height: CGFloat = 18.0
        let size = NSSize(width: width, height: height)

        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let pillRect = CGRect(x: 0.5, y: 1.0, width: width - 1.0, height: height - 2.0)
            let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
            ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.15, blue: 0.15, alpha: 1.0).cgColor)
            ctx.addPath(pillPath)
            ctx.fillPath()

            ctx.setStrokeColor(NSColor(calibratedRed: 0.99, green: 0.45, blue: 0.45, alpha: 0.55).cgColor)
            ctx.setLineWidth(0.75)
            ctx.addPath(pillPath)
            ctx.strokePath()

            let triLeft = leftPadding
            let triBottom: CGFloat = 4.2
            let triTop: CGFloat = 13.8
            let triMidX = triLeft + triangleWidth / 2.0

            let triPath = CGMutablePath()
            triPath.move(to: CGPoint(x: triMidX, y: triTop))
            triPath.addLine(to: CGPoint(x: triLeft + triangleWidth, y: triBottom))
            triPath.addLine(to: CGPoint(x: triLeft, y: triBottom))
            triPath.closeSubpath()

            ctx.setFillColor(NSColor.white.cgColor)
            ctx.setLineJoin(.round)
            ctx.addPath(triPath)
            ctx.fillPath()

            ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.15, blue: 0.15, alpha: 1.0).cgColor)
            ctx.fill(CGRect(x: triMidX - 0.75, y: triBottom + 3.1, width: 1.5, height: 3.6))
            ctx.fillEllipse(in: CGRect(x: triMidX - 0.8, y: triBottom + 1.1, width: 1.6, height: 1.6))

            let textX = leftPadding + triangleWidth + spacing
            let textY = (height - textSize.height) / 2.0 - 0.2
            textStr.draw(at: NSPoint(x: textX, y: textY))

            return true
        }

        image.isTemplate = false
        return image
    }
}
