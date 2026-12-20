import SwiftUI
import Charts

/// Weekly volume for one lift. Bar height is logged volume; gaps show missed weeks.
struct VolumeLoadChart: View {
    var metrics: [ProgressCalculator.SessionMetrics] = []
    var unitAbbreviation: String = "lbs"

    private var weeks: [LiftVolumeWeek] {
        LiftVolumeWeek.lastWeeks(8, metrics: metrics)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How much volume are you hitting?")
                .font(.title3.bold())
            Text("Each bar is one week of this lift. Height is total weight × reps. A short or empty bar means less logged work that week.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(ProgressVolumeCopy.loggedVolumeDisclaimer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if metrics.isEmpty {
                emptyState
            } else {
                Chart(weeks) { week in
                    BarMark(
                        x: .value("Week", week.weekStart, unit: .weekOfYear),
                        y: .value("Volume", week.volume)
                    )
                    .foregroundStyle(week.sessionCount == 0 ? GymTheme.cardElevated : GymChartPalette.primary)
                    .cornerRadius(4)
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine().foregroundStyle(GymChartPalette.grid)
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                Text(Self.compactVolume(number))
                                    .foregroundStyle(GymChartPalette.axis)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                            .foregroundStyle(GymChartPalette.axis)
                    }
                }
                .chartLegend(.hidden)
                .frame(height: 180)
                .accessibilityLabel(accessibilitySummary)

                Text(volumeCaption)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)

                Text("Volume axis starts at zero. Units: \(unitAbbreviation).")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var volumeCaption: String {
        guard let latestWeek = weeks.last else { return "No volume logged yet." }
        let latestText = "\(Self.compactVolume(latestWeek.volume)) \(unitAbbreviation) this week"
        guard weeks.count >= 2 else { return latestText + "." }
        let previous = weeks[weeks.count - 2]
        if latestWeek.sessionCount == 0 && previous.volume <= 0 {
            return "No volume logged this week or last week."
        }
        if previous.volume <= 0 {
            return latestText + ". Last week had no volume to compare."
        }
        let delta = latestWeek.volume - previous.volume
        if abs(delta) < 1 {
            return latestText + ". Same as last week."
        }
        let direction = delta > 0 ? "up" : "down"
        return latestText + ". \(direction.capitalized) \(Self.compactVolume(abs(delta))) \(unitAbbreviation) from last week."
    }

    private var accessibilitySummary: String {
        "Weekly volume for this lift. \(volumeCaption)"
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No volume yet")
                .font(.headline)
            Text("Log a workout to see weekly volume for this lift.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }

    static func compactVolume(_ value: Double) -> String {
        if value >= 1000 {
            return String(format: "%.1fk", value / 1000).replacingOccurrences(of: ".0k", with: "k")
        }
        return String(format: "%.0f", value)
    }
}

struct LiftVolumeWeek: Identifiable {
    var id: Date { weekStart }
    let weekStart: Date
    let volume: Double
    let sessionCount: Int

    static func lastWeeks(
        _ count: Int,
        metrics: [ProgressCalculator.SessionMetrics],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [LiftVolumeWeek] {
        let thisWeek = ProgressCalculator.weekBounds(containing: now, calendar: calendar).start
        return (0..<count).reversed().compactMap { offset in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: thisWeek) else { return nil }
            let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) ?? start
            let inWeek = metrics.filter { $0.date >= start && $0.date < end }
            return LiftVolumeWeek(
                weekStart: start,
                volume: inWeek.reduce(0) { $0 + $1.volumeLoad },
                sessionCount: inWeek.count
            )
        }
    }
}

#Preview {
    VolumeLoadChart(
        metrics: [
            previewVolumeMetric(daysAgo: 16, volume: 2400),
            previewVolumeMetric(daysAgo: 9, volume: 2800),
            previewVolumeMetric(daysAgo: 2, volume: 3100)
        ]
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    .padding()
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}

private func previewVolumeMetric(daysAgo: Int, volume: Double) -> ProgressCalculator.SessionMetrics {
    ProgressCalculator.SessionMetrics(
        sessionExerciseID: UUID(),
        sessionID: UUID(),
        date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now,
        peakLoad: 100,
        volumeLoad: volume,
        estimatedOneRepMax: 120,
        strengthSets: 1,
        hypertrophySets: 2,
        enduranceSets: 0
    )
}
