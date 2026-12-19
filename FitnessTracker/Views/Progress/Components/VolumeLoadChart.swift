import SwiftUI
import Charts

/// Peak load and volume as small multiples (skill: avoid dual-axis charts).
/// Each series is its own plot so the lines never share a scale or overlap.
struct VolumeLoadChart: View {
    var metrics: [ProgressCalculator.SessionMetrics] = []
    var unitAbbreviation: String = "lbs"

    private var peakDomain: ClosedRange<Double>? {
        GymChartScale.zoomedDomain(values: metrics.map(\.peakLoad))
    }

    private var volumeDomain: ClosedRange<Double>? {
        GymChartScale.zoomedDomain(values: metrics.map(\.volumeLoad))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Load & Volume")
                .font(.title3.bold())
            Text("Peak set weight and total volume over sessions — separate scales, same dates.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(ProgressVolumeCopy.loggedVolumeDisclaimer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if metrics.isEmpty {
                emptyState
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    smallMultiple(
                        title: "Peak load",
                        unit: unitAbbreviation,
                        accessibility: peakAccessibility,
                        yDomain: peakDomain,
                        tint: GymChartPalette.secondary
                    ) { point in
                        point.peakLoad
                    }

                    smallMultiple(
                        title: "Session volume",
                        unit: unitAbbreviation,
                        accessibility: volumeAccessibility,
                        yDomain: volumeDomain,
                        tint: GymChartPalette.primary
                    ) { point in
                        point.volumeLoad
                    }
                }

                Text("Y-axis zoomed to your range (not from zero) so small changes read clearly.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func smallMultiple(
        title: String,
        unit: String,
        accessibility: String,
        yDomain: ClosedRange<Double>?,
        tint: Color,
        value: @escaping (ProgressCalculator.SessionMetrics) -> Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(unit)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Chart(metrics) { point in
                LineMark(
                    x: .value("Date", point.date),
                    y: .value(title, value(point))
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 2.5))

                PointMark(
                    x: .value("Date", point.date),
                    y: .value(title, value(point))
                )
                .foregroundStyle(tint)
                .symbolSize(28)
            }
            .chartYScale(domain: yDomain ?? 0...1)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(GymChartPalette.grid)
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                        .foregroundStyle(GymChartPalette.axis)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(GymChartPalette.grid)
                    AxisValueLabel().foregroundStyle(GymChartPalette.axis)
                }
            }
            .chartLegend(.hidden)
            .frame(height: 168)
            .padding(.top, 4)
            .accessibilityLabel(accessibility)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GymTheme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipped()
    }

    private var peakAccessibility: String {
        guard let last = metrics.last else { return "Peak load chart with no data" }
        let best = metrics.map(\.peakLoad).max() ?? last.peakLoad
        return "Peak load trend, zoomed scale. Latest \(String(format: "%.0f", last.peakLoad)) \(unitAbbreviation), best \(String(format: "%.0f", best))."
    }

    private var volumeAccessibility: String {
        guard let last = metrics.last else { return "Volume chart with no data" }
        return "Session volume trend, zoomed scale. Latest \(String(format: "%.0f", last.volumeLoad)) \(unitAbbreviation)."
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No volume yet")
                .font(.headline)
            Text("Log a workout to see peak load and volume.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }
}

#Preview {
    VolumeLoadChart(
        metrics: [
            sampleMetric(daysAgo: 14, peak: 185, volume: 4200, e1rm: 210),
            sampleMetric(daysAgo: 7, peak: 195, volume: 5100, e1rm: 220),
            sampleMetric(daysAgo: 0, peak: 205, volume: 5600, e1rm: 230)
        ]
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    .padding()
    .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

private func sampleMetric(
    daysAgo: Int,
    peak: Double,
    volume: Double,
    e1rm: Double
) -> ProgressCalculator.SessionMetrics {
    ProgressCalculator.SessionMetrics(
        sessionExerciseID: UUID(),
        sessionID: UUID(),
        date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now,
        peakLoad: peak,
        volumeLoad: volume,
        estimatedOneRepMax: e1rm,
        strengthSets: 2,
        hypertrophySets: 3,
        enduranceSets: 0
    )
}
