import AppKit
import CoreGraphics
import Foundation

/// Renders crisp Retina macOS menu bar icons in two user-selectable layouts:
/// 1. `singleIcon`: One compact unified icon (left = 5h, right = 7d; one row per active agent).
/// 2. `allAgents`: Expanded per-agent columns (`A`, `C`, `L`) with labeled `5h` and `7d` bars side-by-side.
///
/// Smart alert transitions:
/// - Unacknowledged low quota (`1%–10%`): Vivid red capsule (`⚠ CDX 5h 7%`).
/// - Depleted (`0%`) or dismissed low quota: Returns immediately to live multi-agent bars so other agents
///   stay visible, while the depleted/low bar renders cleanly in red (empty red outline for `0%`).
/// - Ready again (when a watched quota recovers after reset): Vivid emerald green capsule (`✓ CDX 5h Ready`).
public enum MenuBarIconRenderer {
    public struct RenderMetrics: Equatable, Sendable {
        public let width: CGFloat
        public let height: CGFloat
        public let isTemplate: Bool
        public let displayedAgentCount: Int
        public let modeDescription: String
    }

    public static func describe(
        summary: AggregatedQuotaSummary,
        style: MenuBarDisplayStyle = .allAgents
    ) -> RenderMetrics {
        let stats = activeStats(from: summary)

        switch summary.menuBarPresentation {
        case .criticalCapsule:
            let text = criticalLabelText(for: summary)
            let estWidth = max(78, CGFloat(text.count) * 6.8 + 26)
            return RenderMetrics(
                width: estWidth,
                height: 18,
                isTemplate: false,
                displayedAgentCount: stats.count,
                modeDescription: "critical-alert:\(text)"
            )
        case .readyCapsule:
            let text = readyLabelText(for: summary)
            let estWidth = max(84, CGFloat(text.count) * 6.8 + 26)
            return RenderMetrics(
                width: estWidth,
                height: 18,
                isTemplate: false,
                displayedAgentCount: stats.count,
                modeDescription: "ready-alert:\(text)"
            )
        case .bars:
            if stats.isEmpty {
                return RenderMetrics(
                    width: 22,
                    height: 18,
                    isTemplate: true,
                    displayedAgentCount: 0,
                    modeDescription: "no-active-agents"
                )
            }
            let hasColorAccent = summary.overallSeverity != .healthy
            let prefix = style == .singleIcon ? "single-icon" : "all-agents"
            let stateWord: String = switch summary.overallSeverity {
            case .healthy: "healthy"
            case .warning: "warning"
            case .critical: "depleted-bars"
            }
            let width: CGFloat = switch style {
            case .singleIcon: hasColorAccent ? 35 : 30
            case .allAgents: allAgentsWidth(agentCount: stats.count, hasAccentDot: hasColorAccent)
            }
            return RenderMetrics(
                width: width,
                height: 18,
                isTemplate: !hasColorAccent,
                displayedAgentCount: stats.count,
                modeDescription: "\(prefix)-\(stateWord):\(stats.count)"
            )
        }
    }

    public static func criticalLabelText(for summary: AggregatedQuotaSummary) -> String {
        guard let primary = summary.primaryCriticalAlert else {
            return "LOW ≤10%"
        }
        let pct = Int((primary.bucket.remainingFraction * 100.0).rounded())
        let count = max(1, summary.activeCriticalBannerAlerts.count)
        let extra = count > 1 ? " +\(count - 1)" : ""
        return "\(primary.agent.shortCode) \(primary.bucket.windowKind.shortBadge) \(pct)%\(extra)"
    }

    public static func readyLabelText(for summary: AggregatedQuotaSummary) -> String {
        guard let primary = summary.primaryReadyNotification else {
            return "READY"
        }
        let activeCount = max(1, summary.unacknowledgedReadyNotifications.count)
        let extra = activeCount > 1 ? " +\(activeCount - 1)" : ""
        let word = primary.isEarlyReset ? "Reset!" : "Ready"
        return "\(primary.agent.shortCode) \(primary.windowKind.shortBadge) \(word)\(extra)"
    }

    /// Renders a pre-rasterized 2x Retina `NSImage` backed by an `NSBitmapImageRep`
    /// so macOS `NSStatusItem` never re-executes CoreGraphics drawing handlers during replicant snapshots.
    public static func render(
        summary: AggregatedQuotaSummary,
        style: MenuBarDisplayStyle = .allAgents,
        isDarkMenuBar: Bool = true,
        forceNonTemplateColor: Bool = false
    ) -> NSImage {
        let rawImage: NSImage
        switch summary.menuBarPresentation {
        case .criticalCapsule:
            rawImage = renderCriticalAlertPill(summary: summary)
        case .readyCapsule:
            rawImage = renderReadyNotificationPill(summary: summary)
        case .bars:
            let stats = activeStats(from: summary)
            if stats.isEmpty {
                rawImage = renderIdleNoAccountIcon(
                    isTemplate: !forceNonTemplateColor,
                    isDarkMenuBar: isDarkMenuBar
                )
            } else {
                let accentSeverity = summary.overallSeverity
                let hasColorAccent = accentSeverity != .healthy
                let isTemplate = !hasColorAccent && !forceNonTemplateColor

                switch style {
                case .singleIcon:
                    rawImage = renderSingleUnifiedIcon(
                        stats: stats,
                        accentSeverity: accentSeverity,
                        isTemplate: isTemplate,
                        isDarkMenuBar: isDarkMenuBar
                    )
                case .allAgents:
                    rawImage = renderAllAgentsMultiBarIcon(
                        stats: stats,
                        accentSeverity: accentSeverity,
                        isTemplate: isTemplate,
                        isDarkMenuBar: isDarkMenuBar
                    )
                }
            }
        }
        return rasterizeRetina(rawImage, scale: 2.0)
    }

    private static func rasterizeRetina(_ source: NSImage, scale: CGFloat = 2.0) -> NSImage {
        let ptSize = source.size
        let pxW = max(1, Int(ceil(ptSize.width * scale)))
        let pxH = max(1, Int(ceil(ptSize.height * scale)))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pxW,
            pixelsHigh: pxH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return source
        }
        rep.size = ptSize

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            source.draw(
                in: NSRect(origin: .zero, size: ptSize),
                from: .zero,
                operation: .copy,
                fraction: 1.0
            )
            ctx.flushGraphics()
        }
        NSGraphicsContext.restoreGraphicsState()

        let result = NSImage(size: ptSize)
        result.addRepresentation(rep)
        result.isTemplate = source.isTemplate
        result.cacheMode = .always
        return result
    }

    private static func activeStats(from summary: AggregatedQuotaSummary) -> [AgentMenuBarStat] {
        summary.agentStats.filter(\.isActive)
    }

    private static func paletteColors(isTemplate: Bool, isDarkMenuBar: Bool) -> (base: NSColor, amber: NSColor, red: NSColor) {
        let base: NSColor = isTemplate
            ? .black
            : (isDarkMenuBar ? NSColor(white: 0.96, alpha: 0.95) : NSColor(white: 0.12, alpha: 0.92))
        let amber = isDarkMenuBar
            ? NSColor(calibratedRed: 0.96, green: 0.62, blue: 0.04, alpha: 1.0)
            : NSColor(calibratedRed: 0.82, green: 0.44, blue: 0.02, alpha: 1.0)
        let red = isDarkMenuBar
            ? NSColor(calibratedRed: 0.95, green: 0.28, blue: 0.28, alpha: 1.0)
            : NSColor(calibratedRed: 0.82, green: 0.14, blue: 0.14, alpha: 1.0)
        return (base, amber, red)
    }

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
            ctx.setFillColor(color.withAlphaComponent(0.6).cgColor)
            ctx.fill(CGRect(x: 7.0, y: 8.25, width: 8.0, height: 1.5))
            return true
        }
        image.isTemplate = isTemplate
        return image
    }

    // MARK: - Mode 1: Single Unified Matrix Icon (Columns = active agents, Top = 5h, Bottom = 7d)

    private static func renderSingleUnifiedIcon(
        stats: [AgentMenuBarStat],
        accentSeverity: QuotaSeverity,
        isTemplate: Bool,
        isDarkMenuBar: Bool
    ) -> NSImage {
        let hasDot = accentSeverity != .healthy
        let boxWidth: CGFloat = 29.0
        let width: CGFloat = hasDot ? 35.0 : 30.0
        let height: CGFloat = 18.0
        let size = NSSize(width: width, height: height)

        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let colors = paletteColors(isTemplate: isTemplate, isDarkMenuBar: isDarkMenuBar)

            let frameRect = CGRect(x: 0.5, y: 1.0, width: boxWidth, height: 16.0)
            let framePath = CGPath(roundedRect: frameRect, cornerWidth: 3.6, cornerHeight: 3.6, transform: nil)
            ctx.setStrokeColor(colors.base.withAlphaComponent(0.78).cgColor)
            ctx.setLineWidth(1.0)
            ctx.addPath(framePath)
            ctx.strokePath()

            let displayCols = Array(stats.prefix(3))
            let colCount = max(1, displayCols.count)
            let innerPaddingX: CGFloat = 2.2
            let colGap: CGFloat = colCount == 3 ? 2.0 : 2.6
            let availableW = frameRect.width - innerPaddingX * 2.0 - colGap * CGFloat(colCount - 1)
            let cellW = availableW / CGFloat(colCount)

            let innerPaddingY: CGFloat = 2.8
            let rowGap: CGFloat = 2.2
            let barH = (frameRect.height - innerPaddingY * 2.0 - rowGap) / 2.0
            let bottomY = frameRect.minY + innerPaddingY
            let topY = bottomY + barH + rowGap

            func drawCell(x: CGFloat, y: CGFloat, fraction: Double?, severity: QuotaSeverity, depleted: Bool) {
                let trackRect = CGRect(x: x, y: y, width: cellW, height: barH)
                let radius = barH / 2.0
                let trackPath = CGPath(roundedRect: trackRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

                let cellColor: NSColor = switch severity {
                case .healthy: colors.base
                case .warning: colors.amber
                case .critical: colors.red
                }

                if depleted {
                    // Empty red-outlined pill so user clearly sees 0% while other columns stay live
                    ctx.setFillColor(colors.red.withAlphaComponent(0.18).cgColor)
                    ctx.addPath(trackPath)
                    ctx.fillPath()
                    ctx.setStrokeColor(colors.red.withAlphaComponent(0.95).cgColor)
                    ctx.setLineWidth(0.9)
                    ctx.addPath(trackPath)
                    ctx.strokePath()
                    return
                }

                ctx.setFillColor(cellColor.withAlphaComponent(severity == .healthy ? 0.20 : 0.28).cgColor)
                ctx.addPath(trackPath)
                ctx.fillPath()

                if let fraction {
                    let clamped = max(0.12, min(1.0, fraction))
                    let fillW = max(barH, cellW * CGFloat(clamped))
                    let fillRect = CGRect(x: x, y: y, width: fillW, height: barH)
                    let fillPath = CGPath(roundedRect: fillRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
                    ctx.setFillColor(cellColor.cgColor)
                    ctx.addPath(fillPath)
                    ctx.fillPath()
                }
            }

            for (idx, stat) in displayCols.enumerated() {
                let colX = frameRect.minX + innerPaddingX + CGFloat(idx) * (cellW + colGap)
                if idx > 0 {
                    let sepX = colX - colGap / 2.0
                    ctx.setStrokeColor(colors.base.withAlphaComponent(0.32).cgColor)
                    ctx.setLineWidth(0.75)
                    ctx.move(to: CGPoint(x: sepX, y: frameRect.minY + 2.2))
                    ctx.addLine(to: CGPoint(x: sepX, y: frameRect.maxY - 2.2))
                    ctx.strokePath()
                }

                // TOP row = 5h / Daily (matches popover & Per-Agent mode)
                drawCell(
                    x: colX,
                    y: topY,
                    fraction: stat.shortTermFraction,
                    severity: stat.shortTermSeverity,
                    depleted: stat.shortTermDepleted
                )
                // BOTTOM row = 7d / Weekly (matches popover & Per-Agent mode)
                drawCell(
                    x: colX,
                    y: bottomY,
                    fraction: stat.weeklyFraction,
                    severity: stat.weeklySeverity,
                    depleted: stat.weeklyDepleted
                )
            }

            if hasDot {
                let dotColor = accentSeverity == .critical ? colors.red : colors.amber
                let dotRect = CGRect(x: width - 4.4, y: (height - 4.0) / 2.0, width: 4.0, height: 4.0)
                ctx.setFillColor(dotColor.cgColor)
                ctx.fillEllipse(in: dotRect)
            }

            return true
        }

        image.isTemplate = isTemplate
        return image
    }

    // MARK: - Mode 2: Per-Agent Expanded Menu Bar Icon

    private static let axisWidth: CGFloat = 11.5
    private static let agentClusterWidth: CGFloat = 29.0
    private static let agentClusterGap: CGFloat = 5.5

    private static func allAgentsWidth(agentCount: Int, hasAccentDot: Bool) -> CGFloat {
        let clusters = CGFloat(max(1, agentCount))
        let gaps = CGFloat(max(0, agentCount - 1)) * agentClusterGap
        let trailing: CGFloat = hasAccentDot ? 6.0 : 1.5
        return ceil(axisWidth + 3.0 + clusters * agentClusterWidth + gaps + trailing)
    }

    private static func renderAllAgentsMultiBarIcon(
        stats: [AgentMenuBarStat],
        accentSeverity: QuotaSeverity,
        isTemplate: Bool,
        isDarkMenuBar: Bool
    ) -> NSImage {
        let hasDot = accentSeverity != .healthy
        let width = allAgentsWidth(agentCount: stats.count, hasAccentDot: hasDot)
        let height: CGFloat = 18.0
        let size = NSSize(width: width, height: height)

        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let colors = paletteColors(isTemplate: isTemplate, isDarkMenuBar: isDarkMenuBar)
            let axisFont = NSFont.monospacedSystemFont(ofSize: 6.5, weight: .bold)
            let monogramFont = NSFont.systemFont(ofSize: 8.5, weight: .heavy)

            func color(for severity: QuotaSeverity) -> NSColor {
                switch severity {
                case .healthy: return colors.base
                case .warning: return colors.amber
                case .critical: return colors.red
                }
            }

            let maxShortSev = stats.map(\.shortTermSeverity).max() ?? .healthy
            let maxWeekSev = stats.map(\.weeklySeverity).max() ?? .healthy

            NSAttributedString(string: "5h", attributes: [
                .font: axisFont,
                .foregroundColor: maxShortSev == .healthy ? colors.base.withAlphaComponent(0.85) : color(for: maxShortSev)
            ]).draw(at: NSPoint(x: 0.5, y: 9.0))

            NSAttributedString(string: "7d", attributes: [
                .font: axisFont,
                .foregroundColor: maxWeekSev == .healthy ? colors.base.withAlphaComponent(0.85) : color(for: maxWeekSev)
            ]).draw(at: NSPoint(x: 0.5, y: 1.2))

            func drawMiniBar(
                x: CGFloat,
                y: CGFloat,
                width: CGFloat,
                fraction: Double?,
                severity: QuotaSeverity,
                depleted: Bool
            ) {
                let trackRect = CGRect(x: x, y: y, width: width, height: 4.8)
                let trackPath = CGPath(roundedRect: trackRect, cornerWidth: 2.0, cornerHeight: 2.0, transform: nil)
                let barColor = color(for: severity)

                if depleted {
                    ctx.setFillColor(colors.red.withAlphaComponent(0.16).cgColor)
                    ctx.addPath(trackPath)
                    ctx.fillPath()
                    ctx.setStrokeColor(colors.red.withAlphaComponent(0.95).cgColor)
                    ctx.setLineWidth(1.0)
                    ctx.addPath(trackPath)
                    ctx.strokePath()
                    return
                }

                ctx.setStrokeColor(barColor.withAlphaComponent(severity == .healthy ? 0.72 : 0.96).cgColor)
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
                    ctx.setFillColor(barColor.cgColor)
                    ctx.addPath(fillPath)
                    ctx.fillPath()
                }
            }

            var cursorX = axisWidth + 3.0
            for (index, stat) in stats.enumerated() {
                if index > 0 {
                    let sepX = cursorX - agentClusterGap / 2.0
                    ctx.setStrokeColor(colors.base.withAlphaComponent(0.26).cgColor)
                    ctx.setLineWidth(0.75)
                    ctx.move(to: CGPoint(x: sepX, y: 3.0))
                    ctx.addLine(to: CGPoint(x: sepX, y: 15.0))
                    ctx.strokePath()
                }

                let monoColor = color(for: stat.overallSeverity)
                let monoStr = NSAttributedString(
                    string: stat.agent.menuBarMonogram,
                    attributes: [.font: monogramFont, .foregroundColor: monoColor]
                )
                let monoSize = monoStr.size()
                monoStr.draw(at: NSPoint(x: cursorX, y: (height - monoSize.height) / 2.0 - 0.3))

                let barX = cursorX + 9.5
                let barWidth: CGFloat = 18.5

                drawMiniBar(
                    x: barX,
                    y: 10.6,
                    width: barWidth,
                    fraction: stat.shortTermFraction,
                    severity: stat.shortTermSeverity,
                    depleted: stat.shortTermDepleted
                )

                drawMiniBar(
                    x: barX,
                    y: 2.8,
                    width: barWidth,
                    fraction: stat.weeklyFraction,
                    severity: stat.weeklySeverity,
                    depleted: stat.weeklyDepleted
                )

                cursorX += agentClusterWidth + agentClusterGap
            }

            if hasDot {
                let dotColor = accentSeverity == .critical ? colors.red : colors.amber
                let dotRect = CGRect(x: width - 4.8, y: (height - 4.0) / 2.0, width: 4.0, height: 4.0)
                ctx.setFillColor(dotColor.cgColor)
                ctx.fillEllipse(in: dotRect)
            }

            return true
        }

        image.isTemplate = isTemplate
        return image
    }

    // MARK: - Critical Alert Capsule (Red, Unacknowledged 1%–10%)

    private static func renderCriticalAlertPill(summary: AggregatedQuotaSummary) -> NSImage {
        let label = criticalLabelText(for: summary)
        return renderStatusCapsule(
            label: label,
            fillColor: NSColor(calibratedRed: 0.86, green: 0.15, blue: 0.15, alpha: 1.0),
            rimColor: NSColor(calibratedRed: 0.99, green: 0.45, blue: 0.45, alpha: 0.55),
            glyph: .warningTriangle
        )
    }

    // MARK: - Ready Again / Surprise Early Reset Notification Capsule

    private static func renderReadyNotificationPill(summary: AggregatedQuotaSummary) -> NSImage {
        let label = readyLabelText(for: summary)
        let isEarly = summary.primaryReadyNotification?.isEarlyReset == true
        return renderStatusCapsule(
            label: label,
            fillColor: isEarly
                ? NSColor(calibratedRed: 0.05, green: 0.61, blue: 0.50, alpha: 1.0)
                : NSColor(calibratedRed: 0.09, green: 0.64, blue: 0.32, alpha: 1.0),
            rimColor: isEarly
                ? NSColor(calibratedRed: 0.42, green: 0.96, blue: 0.85, alpha: 0.58)
                : NSColor(calibratedRed: 0.45, green: 0.95, blue: 0.65, alpha: 0.55),
            glyph: isEarly ? .sparkle : .checkmarkCircle
        )
    }

    private enum CapsuleGlyph {
        case warningTriangle
        case checkmarkCircle
        case sparkle
    }

    private static func renderStatusCapsule(
        label: String,
        fillColor: NSColor,
        rimColor: NSColor,
        glyph: CapsuleGlyph
    ) -> NSImage {
        let font = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        let textStr = NSAttributedString(string: label, attributes: attrs)
        let textSize = textStr.size()

        let leftPadding: CGFloat = 5.5
        let glyphWidth: CGFloat = 10.5
        let spacing: CGFloat = 4.0
        let rightPadding: CGFloat = 6.0
        let width = ceil(leftPadding + glyphWidth + spacing + textSize.width + rightPadding)
        let height: CGFloat = 18.0
        let size = NSSize(width: width, height: height)

        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let pillRect = CGRect(x: 0.5, y: 1.0, width: width - 1.0, height: height - 2.0)
            let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
            ctx.setFillColor(fillColor.cgColor)
            ctx.addPath(pillPath)
            ctx.fillPath()

            ctx.setStrokeColor(rimColor.cgColor)
            ctx.setLineWidth(0.75)
            ctx.addPath(pillPath)
            ctx.strokePath()

            switch glyph {
            case .warningTriangle:
                let triLeft = leftPadding
                let triBottom: CGFloat = 4.2
                let triTop: CGFloat = 13.8
                let triMidX = triLeft + glyphWidth / 2.0
                let triPath = CGMutablePath()
                triPath.move(to: CGPoint(x: triMidX, y: triTop))
                triPath.addLine(to: CGPoint(x: triLeft + glyphWidth, y: triBottom))
                triPath.addLine(to: CGPoint(x: triLeft, y: triBottom))
                triPath.closeSubpath()
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.setLineJoin(.round)
                ctx.addPath(triPath)
                ctx.fillPath()
                ctx.setFillColor(fillColor.cgColor)
                ctx.fill(CGRect(x: triMidX - 0.75, y: triBottom + 3.1, width: 1.5, height: 3.6))
                ctx.fillEllipse(in: CGRect(x: triMidX - 0.8, y: triBottom + 1.1, width: 1.6, height: 1.6))

            case .checkmarkCircle:
                let circleRect = CGRect(x: leftPadding + 0.2, y: 4.0, width: 10.0, height: 10.0)
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fillEllipse(in: circleRect)
                ctx.setStrokeColor(fillColor.cgColor)
                ctx.setLineWidth(1.6)
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.move(to: CGPoint(x: circleRect.minX + 2.5, y: circleRect.midY - 0.1))
                ctx.addLine(to: CGPoint(x: circleRect.minX + 4.3, y: circleRect.minY + 2.8))
                ctx.addLine(to: CGPoint(x: circleRect.maxX - 2.3, y: circleRect.maxY - 2.9))
                ctx.strokePath()

            case .sparkle:
                let cx = leftPadding + glyphWidth / 2.0
                let cy: CGFloat = 9.0
                let outer: CGFloat = 5.0
                let inner: CGFloat = 1.65
                let starPath = CGMutablePath()
                starPath.move(to: CGPoint(x: cx, y: cy + outer))
                starPath.addLine(to: CGPoint(x: cx + inner, y: cy + inner))
                starPath.addLine(to: CGPoint(x: cx + outer, y: cy))
                starPath.addLine(to: CGPoint(x: cx + inner, y: cy - inner))
                starPath.addLine(to: CGPoint(x: cx, y: cy - outer))
                starPath.addLine(to: CGPoint(x: cx - inner, y: cy - inner))
                starPath.addLine(to: CGPoint(x: cx - outer, y: cy))
                starPath.addLine(to: CGPoint(x: cx - inner, y: cy + inner))
                starPath.closeSubpath()
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.addPath(starPath)
                ctx.fillPath()
            }

            let textX = leftPadding + glyphWidth + spacing
            let textY = (height - textSize.height) / 2.0 - 0.2
            textStr.draw(at: NSPoint(x: textX, y: textY))

            return true
        }

        image.isTemplate = false
        return image
    }
}
