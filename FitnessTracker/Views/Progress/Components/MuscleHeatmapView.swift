import SwiftUI

/// Body diagram colored by weekly volume / progress status per muscle group.
struct MuscleHeatmapView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var volumes: [MuscleGroup: Double] = [:]
    var statuses: [MuscleGroup: ProgressStatus] = [:]
    var onSelect: ((MuscleGroup) -> Void)?

    /// Two columns on the phone. Three once there is room for names like Quadriceps.
    private var columns: [GridItem] {
        let count = horizontalSizeClass == .regular ? 3 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 16), count: count)
    }

    private let primaryGroups: [MuscleGroup] = [
        .chest, .back, .shoulders, .biceps, .triceps,
        .quadriceps, .hamstrings, .glutes, .calves, .core
    ]

    private var maxVolume: Double {
        max(volumes.values.max() ?? 0, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Muscle Heatmap")
                .font(.title3.bold())
            Text(ProgressVolumeCopy.muscleGroupDisclaimer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(primaryGroups, id: \.self) { group in
                    Button {
                        onSelect?(group)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group.rawValue)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Text(volumeLabel(group))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Circle()
                                .fill(color(for: group))
                                .frame(width: 14, height: 14)
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(GymTheme.card)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(color(for: group).opacity(intensity(for: group) * 0.35))
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func volumeLabel(_ group: MuscleGroup) -> String {
        let volume = volumes[group] ?? 0
        if volume <= 0 { return "No volume this week" }
        return String(format: "%.0f vol", volume)
    }

    private func intensity(for group: MuscleGroup) -> Double {
        let volume = volumes[group] ?? 0
        guard volume > 0 else { return 0.08 }
        return min(1, volume / maxVolume)
    }

    private func color(for group: MuscleGroup) -> Color {
        if let status = statuses[group], status != .insufficientData {
            return GymTheme.statusColor(status)
        }
        let volume = volumes[group] ?? 0
        return volume > 0 ? GymTheme.accent : Color.secondary
    }
}

#Preview {
    MuscleHeatmapView(
        volumes: [.chest: 12000, .back: 8000],
        statuses: [.chest: .gettingStronger, .back: .plateauing]
    )
    .padding(20)
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}
