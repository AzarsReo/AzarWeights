import SwiftUI

/// Where the primary muscle is visible on the body diagram.
enum MuscleBodySite: String {
    case front
    case back
    case both
    case none

    var voiceOverPhrase: String {
        switch self {
        case .front: return "on the front"
        case .back: return "on the back"
        case .both: return "on the front and back"
        case .none: return "on neither side"
        }
    }
}

extension MuscleGroup {
    /// Anatomical visibility for a single primary group. No secondary-muscle data.
    var bodySite: MuscleBodySite {
        switch self {
        case .chest, .biceps, .quadriceps, .core:
            return .front
        case .back, .triceps, .hamstrings, .glutes:
            return .back
        case .shoulders, .calves, .forearms, .neck:
            return .both
        case .cardio:
            return .none
        }
    }

    /// Asset suffix shared by the front and back muscle masks.
    var heatmapAssetName: String? {
        switch self {
        case .chest: return "Chest"
        case .back: return "Back"
        case .shoulders: return "Shoulders"
        case .biceps: return "Biceps"
        case .triceps: return "Triceps"
        case .quadriceps: return "Quadriceps"
        case .hamstrings: return "Hamstrings"
        case .glutes: return "Glutes"
        case .calves: return "Calves"
        case .core: return "Core"
        case .forearms: return "Forearms"
        case .neck: return "Neck"
        case .cardio: return nil
        }
    }
}

/// Front and back anatomical figures, with one primary muscle lit for this lift.
struct LiftBodyHeatmapView: View {
    var muscleGroup: MuscleGroup?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var site: MuscleBodySite {
        muscleGroup?.bodySite ?? .none
    }

    private var lightsFront: Bool {
        site == .front || site == .both
    }

    private var lightsBack: Bool {
        site == .back || site == .both
    }

    /// Default figure height. Accessibility Dynamic Type does not shrink the diagram.
    private var figureHeight: CGFloat {
        horizontalSizeClass == .regular ? 380 : 300
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Target muscle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(GymChartPalette.primary)
                .textCase(.uppercase)

            if horizontalSizeClass == .regular {
                HStack(alignment: .center, spacing: 24) {
                    figurePair
                    captionBlock
                        .frame(maxWidth: GymLayout.readableMaxWidth, alignment: .leading)
                }
            } else {
                figurePair
                captionBlock
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voiceOverSummary)
    }

    private var figurePair: some View {
        HStack(alignment: .bottom, spacing: 12) {
            figureColumn(side: .front, lit: lightsFront)
            figureColumn(side: .back, lit: lightsBack)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .frame(maxWidth: horizontalSizeClass == .regular ? 420 : .infinity)
        .background(GymTheme.bodyPlate, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func figureColumn(side: BodySide, lit: Bool) -> some View {
        VStack(spacing: 8) {
            AnatomicalBodyFigure(
                side: side,
                highlighted: lit ? muscleGroup : nil
            )
            .frame(maxWidth: .infinity)
            .frame(height: figureHeight)
            .accessibilityHidden(true)

            Text(side.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var captionBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(muscleTitle)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Text(muscleDetail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if muscleGroup != nil, site != .none {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [GymTheme.bodyHeatHighlight, GymTheme.bodyHeat, GymTheme.bodyHeatShade],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 16, height: 16)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(GymTheme.bodyOutline, lineWidth: 1)
                        )
                        .accessibilityHidden(true)
                    Text("Highlighted muscle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var muscleTitle: String {
        guard let muscleGroup else { return "Unknown" }
        return muscleGroup.rawValue
    }

    private var muscleDetail: String {
        guard let muscleGroup else {
            return "Muscle group unknown. The figure stays unlit."
        }
        if muscleGroup == .cardio {
            return "This lift is cardio. There is no single muscle to light."
        }
        switch site {
        case .front:
            return "\(muscleGroup.rawValue) is highlighted on the front."
        case .back:
            return "\(muscleGroup.rawValue) is highlighted on the back."
        case .both:
            return "\(muscleGroup.rawValue) is highlighted on the front and back."
        case .none:
            return "This lift is cardio. There is no single muscle to light."
        }
    }

    private var voiceOverSummary: String {
        guard let muscleGroup else {
            return "Muscle group unknown. No muscle is highlighted on the front or the back."
        }
        if muscleGroup == .cardio {
            return "This lift is cardio. No muscle is highlighted on the front or the back."
        }
        return "\(muscleGroup.rawValue) highlighted \(site.voiceOverPhrase)."
    }
}

private enum BodySide {
    case front
    case back

    var title: String {
        switch self {
        case .front: return "Front"
        case .back: return "Back"
        }
    }

    var assetSide: String {
        switch self {
        case .front: return "Front"
        case .back: return "Back"
        }
    }
}

/// Grayscale anatomical plate with one muscle region recolored in cyan.
private struct AnatomicalBodyFigure: View {
    var side: BodySide
    var highlighted: MuscleGroup?

    private var baseName: String {
        "LiftBody\(side.assetSide)"
    }

    private var maskName: String? {
        guard let highlighted, let asset = highlighted.heatmapAssetName else { return nil }
        switch (side, highlighted.bodySite) {
        case (.front, .front), (.front, .both), (.back, .back), (.back, .both):
            return "LiftMask\(side.assetSide)\(asset)"
        default:
            return nil
        }
    }

    var body: some View {
        ZStack {
            Image(baseName)
                .resizable()
                .interpolation(.high)
                .scaledToFit()

            if let maskName {
                Image(baseName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .colorMultiply(GymTheme.bodyHeat)
                    .brightness(0.10)
                    .contrast(1.08)
                    .mask {
                        Image(maskName)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                    }
            }
        }
    }
}

#Preview("Chest · front") {
    LiftBodyHeatmapView(muscleGroup: .chest)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

#Preview("Back") {
    LiftBodyHeatmapView(muscleGroup: .back)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

#Preview("Shoulders · both") {
    LiftBodyHeatmapView(muscleGroup: .shoulders)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

#Preview("Cardio · unlit") {
    LiftBodyHeatmapView(muscleGroup: .cardio)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

#Preview("Unknown · unlit") {
    LiftBodyHeatmapView(muscleGroup: nil)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

#Preview("Accessibility type") {
    LiftBodyHeatmapView(muscleGroup: .quadriceps)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .environment(\.dynamicTypeSize, .accessibility3)
        .preferredColorScheme(.dark)
}
