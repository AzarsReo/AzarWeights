import SwiftUI

/// Sorted horizontal bars comparing weekly muscle-group volume (purpose: compare categories).
/// Values sit in their own column so labels never sit on top of the bars.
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

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var sortedRows: [Row] {
        rows
            .filter { $0.volume > 0 || $0.status != .insufficientData }
            .sorted { $0.volume > $1.volume }
    }

    private var maxVolume: Double {
        max(sortedRows.map(\.volume).max() ?? 0, 1)
    }

    private var nameColumnWidth: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 120 : 96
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
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(sortedRows) { row in
                        muscleRow(row)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(accessibilitySummary)

                Text("Volume (\(unitAbbreviation))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)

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
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func muscleRow(_ row: Row) -> some View {
        let fraction = row.volume > 0 ? row.volume / maxVolume : 0
        return HStack(alignment: .center, spacing: 8) {
            Text(row.group.rawValue)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(width: nameColumnWidth, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(GymTheme.cardElevated)
                    Capsule()
                        .fill(GymChartPalette.volumeFill(intensity: 0.35 + 0.65 * fraction))
                        .frame(width: max(row.volume > 0 ? 8 : 0, geo.size.width * fraction))
                }
            }
            .frame(height: 10)

            Text(row.volume > 0 ? String(format: "%.0f", row.volume) : "—")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(minWidth: 52, alignment: .trailing)
        }
        .frame(minHeight: 28)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.group.rawValue), \(String(format: "%.0f", row.volume)) \(unitAbbreviation)")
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
            .init(group: .quadriceps, volume: 75501, status: .plateauing),
            .init(group: .back, volume: 65698, status: .plateauing),
            .init(group: .shoulders, volume: 47775, status: .gettingStronger),
            .init(group: .chest, volume: 34293, status: .gettingStronger),
            .init(group: .hamstrings, volume: 24845, status: .plateauing)
        ]
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    .padding()
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}
