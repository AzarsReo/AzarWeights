import SwiftUI
import Charts

/// Stacked bars of sets by rep range: 1–5 / 6–12 / 13+.
struct RepRangeChart: View {
    var metrics: [ProgressCalculator.SessionMetrics] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Rep Range Distribution")
                .font(.title3.bold())
            if metrics.isEmpty {
                emptyState
            } else {
                Chart {
                    ForEach(metrics) { point in
                        BarMark(
                            x: .value("Date", point.date),
                            y: .value("Sets", point.strengthSets)
                        )
                        .foregroundStyle(by: .value("Range", "1–5"))

                        BarMark(
                            x: .value("Date", point.date),
                            y: .value("Sets", point.hypertrophySets)
                        )
                        .foregroundStyle(by: .value("Range", "6–12"))

                        BarMark(
                            x: .value("Date", point.date),
                            y: .value("Sets", point.enduranceSets)
                        )
                        .foregroundStyle(by: .value("Range", "13+"))
                    }
                }
                .chartForegroundStyleScale([
                    "1–5": GymTheme.danger,
                    "6–12": GymTheme.accent,
                    "13+": GymTheme.info
                ])
                .frame(height: 180)
            }
        }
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
