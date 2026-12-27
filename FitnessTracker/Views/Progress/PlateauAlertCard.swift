import SwiftUI

/// Actionable plateau notification card on the Progress dashboard.
struct PlateauAlertCard: View {
    var title: String = "Workout"
    var status: ProgressStatus = .plateauing
    var message: String = "Plateau alerts will appear here."
    var suggestion: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: iconName)
                    .font(.headline)
                    .foregroundStyle(GymTheme.statusColor(status))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(status.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GymTheme.statusColor(status))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if !suggestion.isEmpty {
                Text(suggestion)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(GymTheme.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(GymTheme.statusColor(status).opacity(0.45), lineWidth: 1)
                )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary)
    }

    /// Workout name first, then status, then the single next action, then the evidence.
    private var spokenSummary: String {
        if suggestion.isEmpty {
            return "\(title). \(status.displayName). \(message)"
        }
        return "\(title). \(status.displayName). \(suggestion) \(message)"
    }

    private var iconName: String {
        switch status {
        case .takingADip: return "arrow.down.right.circle.fill"
        case .confirmedPlateau, .plateauing: return "exclamationmark.triangle.fill"
        default: return "info.circle.fill"
        }
    }
}

#Preview {
    VStack(spacing: 12) {
        PlateauAlertCard(
            title: "Bench Press",
            status: .plateauing,
            message: "Early plateau — 4 sessions flat.",
            suggestion: PlateauDetectionService.suggestion(for: .plateauing)
        )
        PlateauAlertCard(
            title: "Squat",
            status: .confirmedPlateau,
            message: "6 sessions flat.",
            suggestion: PlateauDetectionService.suggestion(for: .confirmedPlateau)
        )
        PlateauAlertCard(
            title: "Chest",
            status: .plateauing,
            message: "Progress stalling — Bench Press and Incline Dumbbell Press both flat.",
            suggestion: PlateauDetectionService.suggestion(for: .plateauing)
        )
    }
    .padding()
    .preferredColorScheme(.dark)
}
