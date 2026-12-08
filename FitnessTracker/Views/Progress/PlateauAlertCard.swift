import SwiftUI

/// Actionable plateau notification card on the Progress dashboard.
struct PlateauAlertCard: View {
    var status: ProgressStatus = .plateauing
    var message: String = "Plateau alerts will appear here."
    var suggestion: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .font(suggestion.isEmpty ? .headline : .subheadline.weight(.semibold))
                    .foregroundStyle(GymTheme.statusColor(status))
                    .accessibilityHidden(true)
                Text(status.displayName)
                    .font(suggestion.isEmpty ? .headline : .subheadline.weight(.semibold))
                Spacer(minLength: 0)
            }

            if !suggestion.isEmpty {
                Text(suggestion)
                    .font(.headline)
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

    /// Status words first, then the single next action, then the evidence.
    private var spokenSummary: String {
        if suggestion.isEmpty {
            return "\(status.displayName). \(message)"
        }
        return "\(status.displayName). \(suggestion) \(message)"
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
    PlateauAlertCard(
        status: .plateauing,
        message: "Bench Press plateauing — 4 sessions flat.",
        suggestion: PlateauDetectionService.suggestion(for: .plateauing)
    )
    .padding()
    .preferredColorScheme(.dark)
}
