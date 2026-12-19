import SwiftUI
import Charts

/// Estimated 1RM trend with area emphasis and PR markers (shape + color, not color alone).
struct E1RMTrendChart: View {
    var metrics: [ProgressCalculator.SessionMetrics] = []
    var prDates: Set<Date> = []
    var unitAbbreviation: String = "lbs"

    private var calendar: Calendar { .current }

    private var yDomain: ClosedRange<Double>? {
        GymChartScale.zoomedDomain(values: metrics.map(\.estimatedOneRepMax))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Estimated 1RM")
                .font(.title3.bold())
            Text("Epley estimate over sessions. Diamonds mark personal records.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if metrics.isEmpty {
                emptyState
            } else {
                Chart {
                    ForEach(metrics) { point in
                        LineMark(
                            x: .value("Date", point.date),
                            y: .value("e1RM", point.estimatedOneRepMax)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(GymChartPalette.primary)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))

                        PointMark(
                            x: .value("Date", point.date),
                            y: .value("e1RM", point.estimatedOneRepMax)
                        )
                        .symbol {
                            if isPR(point.date) {
                                Image(systemName: "diamond.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(GymChartPalette.emphasis)
                            } else {
                                Circle()
                                    .fill(GymChartPalette.primary)
                                    .frame(width: 6, height: 6)
                            }
                        }
                    }
                }
                .chartYScale(domain: yDomain ?? 0...1)
                .chartYAxisLabel(unitAbbreviation)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(GymChartPalette.grid)
                        AxisValueLabel().foregroundStyle(GymChartPalette.axis)
                    }
                }
                .chartYAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(GymChartPalette.grid)
                        AxisValueLabel().foregroundStyle(GymChartPalette.axis)
                    }
                }
                .chartLegend(.hidden)
                .frame(height: 188)
                .padding(.top, 4)
                .accessibilityLabel(accessibilitySummary)

                HStack(spacing: 14) {
                    legendDot(color: GymChartPalette.primary, label: "e1RM")
                    Label("PR", systemImage: "diamond.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(GymChartPalette.emphasis)
                }
                .accessibilityHidden(true)

                Text("Y-axis zoomed to your range (not from zero) so small changes read clearly.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func isPR(_ date: Date) -> Bool {
        prDates.contains(calendar.startOfDay(for: date))
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var accessibilitySummary: String {
        guard let first = metrics.first, let last = metrics.last else {
            return "Estimated 1RM chart with no data"
        }
        let delta = last.estimatedOneRepMax - first.estimatedOneRepMax
        let direction = abs(delta) < 0.5 ? "flat" : (delta > 0 ? "up" : "down")
        return "Estimated 1RM \(direction) from \(String(format: "%.0f", first.estimatedOneRepMax)) to \(String(format: "%.0f", last.estimatedOneRepMax)) \(unitAbbreviation). \(prDates.count) PR markers."
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No strength trend yet")
                .font(.headline)
            Text("Log a workout to see your estimated 1RM over time.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }
}

#Preview {
    E1RMTrendChart()
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
        .padding()
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}
