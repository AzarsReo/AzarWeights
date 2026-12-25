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
                focus: muscleGroup,
                highlighted: lit ? muscleGroup : nil
            )
            .frame(maxWidth: .infinity)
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

/// Shared crop of the 864×1152 plates. Front and back use the same window so the pair stays one scale.
/// The horizontal window drops the empty side margins and keeps the full silhouette, including the hands.
/// The vertical window follows the lit muscle and keeps neighboring anatomy, so front and back stay recognizable.
private struct PlateCrop {
    static let sourceWidth: CGFloat = 864
    static let sourceHeight: CGFloat = 1152
    /// Source pixels. Body content sits inside x 233...630.
    static let originX: CGFloat = 208
    static let width: CGFloat = 448

    var originY: CGFloat
    var height: CGFloat

    var normalizedX: CGFloat { Self.originX / Self.sourceWidth }
    var normalizedY: CGFloat { originY / Self.sourceHeight }
    var normalizedWidth: CGFloat { Self.width / Self.sourceWidth }
    var normalizedHeight: CGFloat { height / Self.sourceHeight }

    /// Width ÷ height of the cropped window, in source pixels. The anatomy is not stretched.
    var aspectRatio: CGFloat {
        Self.width / height
    }

    static func framing(_ muscle: MuscleGroup?) -> PlateCrop {
        let window: (CGFloat, CGFloat)
        switch muscle {
        case .neck:
            window = (16, 430)
        case .shoulders:
            window = (16, 460)
        case .chest:
            window = (16, 500)
        case .back:
            window = (40, 560)
        case .biceps, .triceps:
            window = (40, 600)
        case .forearms:
            window = (140, 640)
        case .core:
            window = (180, 640)
        case .glutes:
            window = (300, 760)
        case .quadriceps, .hamstrings:
            window = (380, 860)
        case .calves:
            window = (560, 1120)
        case .cardio, .none:
            window = (16, 1116)
        }
        return PlateCrop(originY: window.0, height: window.1 - window.0)
    }
}

/// Grayscale anatomical plate with one muscle region recolored in cyan.
/// The plate and its mask share one crop, so the heat stays on the muscle.
private struct AnatomicalBodyFigure: View {
    var side: BodySide
    /// Drives the shared front/back crop, including the unlit side and the unlit cardio state.
    var focus: MuscleGroup?
    var highlighted: MuscleGroup?

    private var crop: PlateCrop { PlateCrop.framing(focus) }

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
        // Height follows the column width and the crop. Dynamic Type does not shrink the diagram.
        Color.clear
            .aspectRatio(crop.aspectRatio, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    croppedFigure(in: geo.size)
                }
            }
            .clipped()
    }

    private func croppedFigure(in size: CGSize) -> some View {
        let imageWidth = size.width / crop.normalizedWidth
        let imageHeight = size.height / crop.normalizedHeight
        return ZStack {
            plateImage
                .frame(width: imageWidth, height: imageHeight)

            if let maskName {
                plateImage
                    .frame(width: imageWidth, height: imageHeight)
                    .colorMultiply(GymTheme.bodyHeat)
                    .brightness(0.10)
                    .contrast(1.08)
                    .mask {
                        Image(maskName)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: imageWidth, height: imageHeight)
                    }
            }
        }
        .frame(width: imageWidth, height: imageHeight)
        .offset(
            x: -crop.normalizedX * imageWidth,
            y: -crop.normalizedY * imageHeight
        )
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    private var plateImage: some View {
        Image(baseName)
            .resizable()
            .interpolation(.high)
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

#Preview("Neck · both") {
    LiftBodyHeatmapView(muscleGroup: .neck)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

#Preview("Glutes · back") {
    LiftBodyHeatmapView(muscleGroup: .glutes)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

#Preview("Calves · both") {
    LiftBodyHeatmapView(muscleGroup: .calves)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

#Preview("Forearms · both") {
    LiftBodyHeatmapView(muscleGroup: .forearms)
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
