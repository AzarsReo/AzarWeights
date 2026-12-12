import SwiftUI
import Charts

/// Stacked composition of sets by rep range (purpose: composition over time).
struct RepRangeChart: View {
    var metrics: [ProgressCalculator.SessionMetrics] = []

    private struct Slice: Identifiable {
        var id: String { "\(date.timeIntervalSince1970)-\(range)" }
        let date: Date
        let range: String
        let sets: Int
    }

    private var slices: [Slice] {
        metrics.flatMap { point in
            [
                Slice(date: point.date, range: "1–5", sets: point.strengthSets),
                Slice(date: point.date, range: "6–12", sets: point.hypertrophySets),
                Slice(date: point.date, range: "13+", sets: point.enduranceSets)
            ]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Rep Range Mix")
                .font(.title3.bold())
            Text("How your logged sets split across strength, hypertrophy, and endurance ranges.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if metrics.isEmpty {
                emptyState
            } else {
                Chart(slices) { slice in
                    BarMark(
                        x: .value("Date", slice.date),
                        y: .value("Sets", slice.sets)
                    )
                    .foregroundStyle(by: .value("Range", slice.range))
                }
                .chartForegroundStyleScale([
                    "1–5": GymChartPalette.magenta,
                    "6–12": GymChartPalette.blue,
                    "13+": GymChartPalette.orange
                ])
                .chartLegend(position: .bottom, alignment: .leading)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(GymChartPalette.grid)
                        AxisValueLabel().foregroundStyle(GymChartPalette.axis)
                    }
                }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisGridLine().foregroundStyle(GymChartPalette.grid)
                        AxisValueLabel().foregroundStyle(GymChartPalette.axis)
                    }
                }
                .chartYAxisLabel("Sets")
                .frame(height: 180)
                .accessibilityLabel(accessibilitySummary)
            }
        }
    }

    private var accessibilitySummary: String {
        let strength = metrics.reduce(0) { $0 + $1.strengthSets }
        let hypertrophy = metrics.reduce(0) { $0 + $1.hypertrophySets }
        let endurance = metrics.reduce(0) { $0 + $1.enduranceSets }
        return "Rep range mix. \(strength) sets at 1 to 5 reps, \(hypertrophy) at 6 to 12, \(endurance) at 13 plus."
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.xaxis")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No rep data yet")
                .font(.headline)
            Text("Log a workout to see how your sets split across rep ranges.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }
}

#Preview {
    RepRangeChart()
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
        .padding()
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}
