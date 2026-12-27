import SwiftUI
import Charts

/// Session-by-session estimated 1RM. One question: is this lift getting stronger?
struct E1RMTrendChart: View {
    var metrics: [ProgressCalculator.SessionMetrics] = []
    var prDates: Set<Date> = []
    var unitAbbreviation: String = "lbs"

    private var calendar: Calendar { .current }

    private var repScoring: Bool {
        ProgressCalculator.usesRepScoring(metrics)
    }

    private var displayUnit: String {
        repScoring ? "reps" : unitAbbreviation
    }

    private var seriesName: String {
        repScoring ? "Reps" : "e1RM"
    }

    private var points: [LiftChartPoint] {
        LiftChartPoint.strengthPoints(from: metrics)
    }

    private var yDomain: ClosedRange<Double>? {
        GymChartScale.zoomedDomain(values: points.map(\.value))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Are you getting stronger?")
                .font(.title3.bold())
            Text(repScoring ? "Best reps by session." : "Estimated 1RM by session.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if points.isEmpty {
                emptyState
            } else {
                Chart(points) { point in
                    LineMark(
                        x: .value("Session", point.index),
                        y: .value("e1RM", point.value)
                    )
                    .interpolationMethod(.linear)
                    .foregroundStyle(by: .value("Series", seriesName))
                    .lineStyle(StrokeStyle(lineWidth: 2.5))

                    PointMark(
                        x: .value("Session", point.index),
                        y: .value("e1RM", point.value)
                    )
                    .foregroundStyle(by: .value("Series", seriesName))
                    .symbolSize(point.isLatest ? 64 : 28)
                    .symbol {
                        if isPR(point.date) {
                            Image(systemName: "diamond.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(GymChartPalette.emphasis)
                        } else {
                            Circle()
                                .fill(GymChartPalette.primary)
                                .frame(width: point.isLatest ? 9 : 6, height: point.isLatest ? 9 : 6)
                        }
                    }
                }
                .chartForegroundStyleScale([
                    seriesName: GymChartPalette.primary
                ])
                .chartLegend(.hidden)
                .chartYScale(domain: yDomain ?? 0...1)
                .chartXAxis {
                    AxisMarks(values: axisIndices) { value in
                        AxisGridLine().foregroundStyle(GymChartPalette.grid)
                        AxisValueLabel {
                            if let index = value.as(Int.self), let point = points.first(where: { $0.index == index }) {
                                Text(point.date, format: .dateTime.month(.abbreviated).day())
                                    .foregroundStyle(GymChartPalette.axis)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(GymChartPalette.grid)
                        AxisValueLabel().foregroundStyle(GymChartPalette.axis)
                    }
                }
                .frame(height: 200)
                .accessibilityLabel(accessibilitySummary)

                if let last = points.last {
                    Text(trendCaption(last: last))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 14) {
                    legendDot(color: GymChartPalette.primary, label: seriesName)
                    Label("PR", systemImage: "diamond.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(GymChartPalette.emphasis)
                }
                .accessibilityHidden(true)

                Text("Zoomed scale · \(displayUnit)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var axisIndices: [Int] {
        guard let last = points.last?.index else { return [] }
        if last <= 2 { return points.map(\.index) }
        let mid = last / 2
        return Array(Set([0, mid, last])).sorted()
    }

    private func isPR(_ date: Date) -> Bool {
        prDates.contains(calendar.startOfDay(for: date))
    }

    private func trendCaption(last: LiftChartPoint) -> String {
        let latest = "Latest \(String(format: "%.0f %@", last.value, displayUnit))."
        guard points.count >= 2 else { return latest }
        let previous = points[points.count - 2]
        let delta = last.value - previous.value
        if abs(delta) < 0.5 {
            return "\(latest) Flat versus the session before."
        }
        let direction = delta > 0 ? "Up" : "Down"
        return "\(latest) \(direction) versus the session before."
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
        guard let last = points.last else {
            return "Strength chart with no data"
        }
        return trendCaption(last: last)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No strength trend yet")
                .font(.headline)
            Text("Log a workout to see whether this lift is getting stronger.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }
}

/// One plotted session, ordered oldest to newest.
struct LiftChartPoint: Identifiable {
    let id: UUID
    let index: Int
    let date: Date
    let value: Double
    let isLatest: Bool

    static func strengthPoints(from metrics: [ProgressCalculator.SessionMetrics]) -> [LiftChartPoint] {
        let ordered = metrics.sorted { $0.date < $1.date }
        return ordered.enumerated().map { index, metric in
            LiftChartPoint(
                id: metric.id,
                index: index,
                date: metric.date,
                value: ProgressCalculator.strengthValue(
                    metric,
                    repScoring: ProgressCalculator.usesRepScoring(metrics)
                ),
                isLatest: index == ordered.count - 1
            )
        }
    }
}

#Preview {
    E1RMTrendChart(
        metrics: [
            previewMetric(daysAgo: 21, e1rm: 120, volume: 2400),
            previewMetric(daysAgo: 14, e1rm: 126, volume: 2600),
            previewMetric(daysAgo: 7, e1rm: 131, volume: 2800),
            previewMetric(daysAgo: 0, e1rm: 136, volume: 3000)
        ]
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    .padding()
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}

private func previewMetric(daysAgo: Int, e1rm: Double, volume: Double) -> ProgressCalculator.SessionMetrics {
    ProgressCalculator.SessionMetrics(
        sessionExerciseID: UUID(),
        sessionID: UUID(),
        date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now,
        peakLoad: e1rm * 0.8,
        volumeLoad: volume,
        estimatedOneRepMax: e1rm,
        strengthSets: 3,
        hypertrophySets: 0,
        enduranceSets: 0
    )
}
