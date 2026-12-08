import SwiftUI
import Charts

/// Smoothed estimated 1RM (Epley) over sessions with PR milestone dots.
struct E1RMTrendChart: View {
    var metrics: [ProgressCalculator.SessionMetrics] = []
    var prDates: Set<Date> = []
    var unitAbbreviation: String = "lbs"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Estimated 1RM")
                .font(.title3.bold())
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
                        .foregroundStyle(GymTheme.accent)

                        PointMark(
                            x: .value("Date", point.date),
                            y: .value("e1RM", point.estimatedOneRepMax)
                        )
                        .foregroundStyle(
                            prDates.contains(Calendar.current.startOfDay(for: point.date))
                                ? GymTheme.warning
                                : GymTheme.accent
                        )
                        .symbolSize(
                            prDates.contains(Calendar.current.startOfDay(for: point.date)) ? 64 : 36
                        )
                    }
                }
                .chartYAxisLabel(unitAbbreviation)
                .frame(height: 180)
            }
        }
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
