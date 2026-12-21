import QuotaMonitorCore
import SwiftUI

struct QuotaBucketRowView: View {
    let bucket: QuotaBucket
    let criticalThreshold: Double
    let now: Date
    var isWatchingForReady: Bool = false
    var onToggleWatchForReady: (() -> Void)? = nil

    private var severity: QuotaSeverity {
        bucket.severity(criticalThreshold: criticalThreshold)
    }

    private var barColor: Color {
        switch severity {
        case .healthy: return Color(red: 0.16, green: 0.72, blue: 0.42)
        case .warning: return Color(red: 0.95, green: 0.60, blue: 0.08)
        case .critical: return Color(red: 0.90, green: 0.22, blue: 0.22)
        }
    }

    private var windowTint: Color {
        switch bucket.windowKind {
        case .shortTerm: return Color(red: 0.08, green: 0.58, blue: 0.76)
        case .weekly: return Color(red: 0.44, green: 0.36, blue: 0.86)
        case .other: return .secondary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                HStack(spacing: 3.5) {
                    Image(systemName: bucket.windowKind.symbolName)
                        .font(.system(size: 8.5, weight: .semibold))
                    Text(bucket.windowKind.displayLabel)
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(windowTint)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(windowTint.opacity(0.14), in: Capsule())

                if severity == .critical {
                    if bucket.isDepleted {
                        Text("DEPLETED")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color(red: 0.96, green: 0.42, blue: 0.42))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.red.opacity(0.18), in: Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(Color.red.opacity(0.45), lineWidth: 0.75)
                            )
                    } else {
                        HStack(spacing: 2.5) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 8.5, weight: .bold))
                            Text("LOW")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color(red: 0.86, green: 0.15, blue: 0.15), in: Capsule())
                    }

                    if let onToggleWatchForReady {
                        Button {
                            onToggleWatchForReady()
                        } label: {
                            Image(systemName: isWatchingForReady ? "bell.badge.fill" : "bell")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(
                                    isWatchingForReady
                                        ? Color(red: 0.14, green: 0.78, blue: 0.44)
                                        : .secondary
                                )
                                .frame(width: 20, height: 17)
                                .background(
                                    isWatchingForReady
                                        ? Color(red: 0.14, green: 0.72, blue: 0.40).opacity(0.18)
                                        : Color.primary.opacity(0.08),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(
                                            isWatchingForReady
                                                ? Color(red: 0.14, green: 0.78, blue: 0.44).opacity(0.55)
                                                : Color.clear,
                                            lineWidth: 0.75
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                        .help(
                            isWatchingForReady
                                ? "Watching — will notify in the menu bar when ready again. Click to mute."
                                : "Notify in the menu bar when this quota resets"
                        )
                    }
                }

                Spacer(minLength: 4)

                Text(
                    QuotaFormatting.resetDescription(
                        for: bucket.resetAt,
                        statusText: bucket.statusText,
                        windowKind: bucket.windowKind,
                        now: now
                    )
                )
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)

                Text(QuotaFormatting.percentString(bucket.remainingFraction))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(severity == .critical ? barColor : .primary)
                    .frame(minWidth: 34, alignment: .trailing)
            }

            GeometryReader { geo in
                let fraction = max(0.0, min(1.0, bucket.remainingFraction))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(bucket.isDepleted ? Color.red.opacity(0.14) : Color.primary.opacity(0.10))
                        .overlay(
                            Capsule()
                                .stroke(bucket.isDepleted ? Color.red.opacity(0.35) : Color.clear, lineWidth: 0.75)
                        )
                    if !bucket.isDepleted {
                        Capsule()
                            .fill(barColor.gradient)
                            .frame(width: max(fraction > 0 ? 4 : 0, geo.size.width * fraction))
                    }
                }
            }
            .frame(height: 6)
        }
        .padding(.vertical, severity == .critical ? 5.5 : 1.5)
        .padding(.horizontal, severity == .critical ? 7 : 0)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(severity == .critical ? Color.red.opacity(bucket.isDepleted ? 0.06 : 0.09) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(severity == .critical ? Color.red.opacity(bucket.isDepleted ? 0.28 : 0.35) : Color.clear, lineWidth: 1)
        )
    }
}
