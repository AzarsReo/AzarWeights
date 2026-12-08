import SwiftUI

/// Status chip: Getting Stronger / Plateauing / Taking a Dip / etc.
struct ProgressStatusBadge: View {
    var status: ProgressStatus = .insufficientData

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbolName)
                .accessibilityHidden(true)
            Text(status.displayName)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(foreground)
        .background(GymTheme.statusColor(status).opacity(0.2), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(GymTheme.statusColor(status).opacity(0.5), lineWidth: 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(status.displayName)
    }

    /// Icon supports the words. Plateauing and Confirmed Plateau share a color, so the label still distinguishes them.
    private var symbolName: String {
        switch status {
        case .gettingStronger:
            return "arrow.up"
        case .buildingCapacity:
            return "arrow.up.right"
        case .plateauing, .confirmedPlateau:
            return "equal"
        case .takingADip:
            return "arrow.down"
        case .insufficientData:
            return "clock"
        }
    }

    private var foreground: Color {
        switch status {
        case .insufficientData: return .secondary
        default: return GymTheme.statusColor(status)
        }
    }
}

#Preview {
    VStack(spacing: 8) {
        ForEach(ProgressStatus.allCases) { status in
            ProgressStatusBadge(status: status)
        }
    }
    .padding()
    .preferredColorScheme(.dark)
}
