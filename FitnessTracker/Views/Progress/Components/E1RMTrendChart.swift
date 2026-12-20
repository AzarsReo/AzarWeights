import SwiftUI
import Charts

/// Session-by-session estimated 1RM. One question: is this lift getting stronger?
struct E1RMTrendChart: View {
    var metrics: [ProgressCalculator.SessionMetrics] = []
    var prDates: Set<Date> = []
    var unitAbbreviation: String = "lbs"

    private var calendar: Calendar { .current }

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
            Text("Estimated 1RM for each session of this lift. Higher means more strength. Diamonds are personal records.")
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
                    .foregroundStyle(by: .value("Series", "e1RM"))
                    .lineStyle(StrokeStyle(lineWidth: 2.5))

                    PointMark(
                        x: .value("Session", point.index),
                        y: .value("e1RM", point.value)
                    )
                    .foregroundStyle(by: .value("Series", "e1RM"))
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
                    "e1RM": GymChartPalette.primary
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

                if let first = points.first, let last = points.last {
                    Text(trendCaption(first: first, last: last))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 14) {
                    legendDot(color: GymChartPalette.primary, label: "e1RM")
                    Label("PR", systemImage: "diamond.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(GymChartPalette.emphasis)
                }
                .accessibilityHidden(true)

                Text("Scale is zoomed to this lift’s range so small changes stay visible. Units: \(unitAbbreviation).")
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

    private func trendCaption(first: LiftChartPoint, last: LiftChartPoint) -> String {
        let delta = last.value - first.value
        let latest = String(format: "%.0f %@", last.value, unitAbbreviation)
        if points.count < 2 {
            return "Latest e1RM \(latest)."
        }
        if abs(delta) < 0.5 {
            return "Latest e1RM \(latest). Flat since the first session on this chart."
        }
        let direction = delta > 0 ? "up" : "down"
        return "Latest e1RM \(latest). \(direction.capitalized) \(String(format: "%.0f", abs(delta))) \(unitAbbreviation) from the first session on this chart."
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
        guard let first = points.first, let last = points.last else {
            return "Strength chart with no data"
        }
        return trendCaption(first: first, last: last)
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
                value: metric.estimatedOneRepMax,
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
