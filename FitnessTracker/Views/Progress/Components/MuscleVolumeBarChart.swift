import SwiftUI
import Charts

/// Sorted horizontal bars comparing weekly muscle-group volume (purpose: compare categories).
/// Status is shown as text + icon beside the bar so color is never the only cue.
struct MuscleVolumeBarChart: View {
    struct Row: Identifiable, Hashable {
        var id: MuscleGroup { group }
        let group: MuscleGroup
        let volume: Double
        let status: ProgressStatus
    }

    var rows: [Row] = []
    var unitAbbreviation: String = "lbs"
    var onSelect: ((MuscleGroup) -> Void)?

    private var sortedRows: [Row] {
        rows
            .filter { $0.volume > 0 || $0.status != .insufficientData }
            .sorted { $0.volume > $1.volume }
    }

    private var maxVolume: Double {
        max(sortedRows.map(\.volume).max() ?? 0, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Muscle Volume")
                .font(.title3.bold())
            Text("This week’s volume by muscle — sorted highest first.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(ProgressVolumeCopy.muscleGroupDisclaimer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if sortedRows.isEmpty {
                emptyState
            } else {
                Chart(sortedRows) { row in
                    BarMark(
                        x: .value("Volume", row.volume),
                        y: .value("Muscle", row.group.rawValue)
                    )
                    .foregroundStyle(GymChartPalette.primary.opacity(0.35 + 0.65 * (row.volume / maxVolume)))
                    .annotation(position: .trailing, alignment: .leading, spacing: 6) {
                        Text(row.volume > 0 ? String(format: "%.0f", row.volume) : "—")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .chartXAxis {
                    AxisMarks(position: .bottom) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(GymChartPalette.grid)
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                Text(String(format: "%.0f", number))
                                    .foregroundStyle(GymChartPalette.axis)
                            }
                        }
                    }
                }
                .chartXAxisLabel("Volume (\(unitAbbreviation))", position: .bottom, alignment: .trailing)
                .chartYAxis {
                    AxisMarks { value in
                        AxisValueLabel {
                            if let name = value.as(String.self) {
                                Text(name)
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }
                .frame(height: CGFloat(max(160, sortedRows.count * 28)))
                .accessibilityLabel(accessibilitySummary)

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(sortedRows.prefix(6)) { row in
                        Button {
                            onSelect?(row.group)
                        } label: {
                            HStack {
                                Text(row.group.rawValue)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Spacer()
                                ProgressStatusBadge(status: row.status)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.xaxis")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No muscle volume this week")
                .font(.headline)
            Text("Log a strength workout to compare muscle groups.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }

    private var accessibilitySummary: String {
        let top = sortedRows.prefix(3).map {
            "\($0.group.rawValue) \(String(format: "%.0f", $0.volume)) \(unitAbbreviation)"
        }.joined(separator: ", ")
        return top.isEmpty
            ? "Muscle volume chart with no data this week"
            : "Muscle volume this week. Top: \(top). \(ProgressVolumeCopy.muscleGroupDisclaimer)"
    }
}

#Preview {
    MuscleVolumeBarChart(
        rows: [
            .init(group: .chest, volume: 12000, status: .gettingStronger),
            .init(group: .back, volume: 9000, status: .plateauing),
            .init(group: .quadriceps, volume: 15000, status: .buildingCapacity)
        ]
    )
    .padding()
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}
