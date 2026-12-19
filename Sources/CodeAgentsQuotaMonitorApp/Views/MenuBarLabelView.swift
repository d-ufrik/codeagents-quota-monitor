import AppKit
import QuotaMonitorCore
import SwiftUI

struct MenuBarLabelView: View {
    let summary: AggregatedQuotaSummary
    let style: MenuBarDisplayStyle
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let icon = MenuBarIconRenderer.render(
            summary: summary,
            style: style,
            isDarkMenuBar: colorScheme == .dark
        )
        Image(nsImage: icon)
            .renderingMode(icon.isTemplate ? .template : .original)
            .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        switch summary.overallSeverity {
        case .critical:
            return "Agent Quota Critical Alert: \(MenuBarIconRenderer.criticalLabelText(for: summary))"
        case .warning:
            return "Agent Quota Low Warning"
        case .healthy:
            let parts = summary.agentStats.filter(\.isActive).map { stat in
                let s5 = stat.shortTermFraction.map { QuotaFormatting.percentString($0) } ?? "-"
                let s7 = stat.weeklyFraction.map { QuotaFormatting.percentString($0) } ?? "-"
                return "\(stat.agent.displayName) 5h \(s5), weekly \(s7)"
            }
            return parts.isEmpty ? "Agent Quotas Healthy" : parts.joined(separator: "; ")
        }
    }
}
