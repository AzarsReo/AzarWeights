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
    var takeaway: String? = nil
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
        dynamicTypeSize.isAccessibilitySize ? 128 : 100
    }

    private var valueColumnWidth: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 72 : 56
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where is this week’s volume going?")
                .font(.title3.bold())
            Text("Each bar is one muscle group. Longer bars are more logged volume. Names, bars, and values sit in separate columns.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(ProgressVolumeCopy.muscleGroupDisclaimer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if sortedRows.isEmpty {
                emptyState
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    headerRow
                    ForEach(sortedRows) { row in
                        muscleRow(row)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(accessibilitySummary)

                Text(takeaway ?? defaultTakeaway)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)

                Text("Bar length starts at zero. Units: \(unitAbbreviation). Tap a row for that muscle.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Text("Muscle")
                .frame(width: nameColumnWidth, alignment: .leading)
            Text("Volume")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(unitAbbreviation)
                .frame(width: valueColumnWidth, alignment: .trailing)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    private func muscleRow(_ row: Row) -> some View {
        let fraction = row.volume > 0 ? row.volume / maxVolume : 0
        return Button {
            onSelect?(row.group)
        } label: {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    accessibilityRow(row, fraction: fraction)
                } else {
                    standardRow(row, fraction: fraction)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(onSelect == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.group.rawValue), \(String(format: "%.0f", row.volume)) \(unitAbbreviation), \(row.status.displayName)")
        .accessibilityAddTraits(.isButton)
    }

    private func standardRow(_ row: Row, fraction: Double) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.group.rawValue)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(row.status.displayName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: nameColumnWidth, alignment: .leading)

            volumeBar(row: row, fraction: fraction)

            Text(row.volume > 0 ? String(format: "%.0f", row.volume) : "—")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: valueColumnWidth, alignment: .trailing)
        }
    }

    private func accessibilityRow(_ row: Row, fraction: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.group.rawValue)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(row.status.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(row.volume > 0 ? String(format: "%.0f %@", row.volume, unitAbbreviation) : "—")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            volumeBar(row: row, fraction: fraction)
        }
    }

    private func volumeBar(row: Row, fraction: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(GymTheme.cardElevated)
                Capsule()
                    .fill(GymChartPalette.volumeFill(intensity: 0.35 + 0.65 * fraction))
                    .frame(width: max(row.volume > 0 ? 8 : 0, geo.size.width * fraction))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 10)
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

    private var defaultTakeaway: String {
        guard let top = sortedRows.first, top.volume > 0 else {
            return "No muscle volume logged this week."
        }
        return "Highest this week: \(top.group.rawValue) at \(String(format: "%.0f", top.volume)) \(unitAbbreviation)."
    }

    private var accessibilitySummary: String {
        let top = sortedRows.prefix(3).map {
            "\($0.group.rawValue) \(String(format: "%.0f", $0.volume)) \(unitAbbreviation)"
        }.joined(separator: ", ")
        return top.isEmpty
            ? "Muscle volume chart with no data this week"
            : "Muscle volume this week. Top: \(top). \(takeaway ?? defaultTakeaway). \(ProgressVolumeCopy.muscleGroupDisclaimer)"
    }
}

#Preview("Muscle volume") {
    MuscleVolumeBarChart(
        rows: [
            .init(group: .quadriceps, volume: 75501, status: .plateauing),
            .init(group: .back, volume: 65698, status: .plateauing),
            .init(group: .shoulders, volume: 47775, status: .gettingStronger),
            .init(group: .chest, volume: 34293, status: .gettingStronger),
            .init(group: .hamstrings, volume: 24845, status: .plateauing)
        ],
        takeaway: "Highest this week: Quadriceps at 75,501 lbs."
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding()
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}

#Preview("Muscle volume empty") {
    MuscleVolumeBarChart(rows: [])
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding()
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}
