import SwiftUI
import Charts

/// Peak load and volume as small multiples (skill: avoid dual-axis charts).
/// Y scales are zoomed to the data so trends are visible (not pinned at zero).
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
                VStack(alignment: .leading, spacing: 20) {
                    smallMultiple(
                        title: "Peak load (\(unitAbbreviation))",
                        accessibility: peakAccessibility,
                        yDomain: peakDomain
                    ) {
                        ForEach(metrics) { point in
                            LineMark(
                                x: .value("Date", point.date),
                                y: .value("Peak", point.peakLoad)
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(GymChartPalette.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 2.5))
                            PointMark(
                                x: .value("Date", point.date),
                                y: .value("Peak", point.peakLoad)
                            )
                            .foregroundStyle(GymChartPalette.secondary)
                            .symbolSize(28)
                        }
                    }

                    smallMultiple(
                        title: "Session volume (\(unitAbbreviation))",
                        accessibility: volumeAccessibility,
                        yDomain: volumeDomain
                    ) {
                        ForEach(metrics) { point in
                            LineMark(
                                x: .value("Date", point.date),
                                y: .value("Volume", point.volumeLoad)
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(GymChartPalette.primary)
                            .lineStyle(StrokeStyle(lineWidth: 2.5))
                            PointMark(
                                x: .value("Date", point.date),
                                y: .value("Volume", point.volumeLoad)
                            )
                            .foregroundStyle(GymChartPalette.primary)
                            .symbolSize(28)
                        }
                    }
                }

                Text("Y-axis zoomed to your range (not from zero) so small changes read clearly.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func smallMultiple<Content: ChartContent>(
        title: String,
        accessibility: String,
        yDomain: ClosedRange<Double>?,
        @ChartContentBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Chart {
                content()
            }
            .chartYScale(domain: yDomain ?? 0...1)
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
            .frame(height: 140)
            .accessibilityLabel(accessibility)
        }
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
    VolumeLoadChart()
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
        .padding()
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}
