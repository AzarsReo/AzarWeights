import SwiftUI

/// Where a muscle is visible on the body diagram.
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
    /// Anatomical visibility for a single muscle group.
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

    func isVisible(onFront: Bool) -> Bool {
        switch bodySite {
        case .front: return onFront
        case .back: return !onFront
        case .both: return true
        case .none: return false
        }
    }

    /// Source-pixel Y span of this group's mask, unioned across front and back plates.
    var maskVerticalBounds: (CGFloat, CGFloat)? {
        switch self {
        case .chest: return (230, 334)
        case .back: return (174, 518)
        case .shoulders: return (207, 296)
        case .biceps: return (285, 425)
        case .triceps: return (283, 431)
        case .quadriceps: return (524, 756)
        case .hamstrings: return (614, 779)
        case .glutes: return (494, 624)
        case .calves: return (786, 1013)
        case .core: return (332, 524)
        case .forearms: return (419, 569)
        case .neck: return (141, 229)
        case .cardio: return nil
        }
    }
}

/// Muscles and emphasis the lift diagram should light. Built from an exercise, or from a primary group alone.
struct LiftMuscleTargets: Equatable {
    var primary: MuscleGroup?
    var secondary: [MuscleGroup]
    var emphasis: MuscleEmphasis?

    init(exercise: Exercise?) {
        self.primary = exercise?.muscleGroupEnum
        self.secondary = exercise?.secondaryMuscleGroupEnums ?? []
        if let emphasis = exercise?.emphasisRegionEnum, emphasis.muscleGroup == exercise?.muscleGroupEnum {
            self.emphasis = emphasis
        } else {
            self.emphasis = nil
        }
    }

    init(primary: MuscleGroup?, secondary: [MuscleGroup] = [], emphasis: MuscleEmphasis? = nil) {
        self.primary = primary
        self.secondary = secondary.filter { $0 != primary && $0 != .cardio }
        if let emphasis, emphasis.muscleGroup == primary {
            self.emphasis = emphasis
        } else {
            self.emphasis = nil
        }
    }

    var litGroups: [MuscleGroup] {
        var groups: [MuscleGroup] = []
        if let primary, primary != .cardio {
            groups.append(primary)
        }
        groups.append(contentsOf: secondary)
        return groups
    }

    var lightsFront: Bool {
        litGroups.contains { $0.isVisible(onFront: true) }
    }

    var lightsBack: Bool {
        litGroups.contains { $0.isVisible(onFront: false) }
    }

    var joinedSecondaryNames: String {
        let names = secondary.map(\.rawValue)
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default:
            return names.dropLast().joined(separator: ", ") + ", and " + names.last!
        }
    }
}

/// Front and back anatomical figures, with the primary muscle, secondaries, and any emphasized region lit.
struct LiftBodyHeatmapView: View {
    var targets: LiftMuscleTargets

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(exercise: Exercise?) {
        self.targets = LiftMuscleTargets(exercise: exercise)
    }

    init(muscleGroup: MuscleGroup?, secondary: [MuscleGroup] = [], emphasis: MuscleEmphasis? = nil) {
        self.targets = LiftMuscleTargets(primary: muscleGroup, secondary: secondary, emphasis: emphasis)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Target muscles")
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
            figureColumn(side: .front, lit: targets.lightsFront)
            figureColumn(side: .back, lit: targets.lightsBack)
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
                targets: targets,
                highlighted: lit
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

            if targets.primary != nil, targets.primary != .cardio {
                legend
            }
        }
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            legendRow(colors: [GymTheme.bodyHeatHighlight, GymTheme.bodyHeat, GymTheme.bodyHeatShade], title: "Primary muscle")
            if !targets.secondary.isEmpty {
                legendRow(colors: [GymTheme.bodyHeatSecondary, GymTheme.bodyHeatSecondary], title: "Secondary muscles")
            }
            if targets.emphasis != nil {
                legendRow(colors: [GymTheme.bodyHeatEmphasis, GymTheme.bodyHeatEmphasis], title: "Emphasized region")
            }
        }
    }

    private func legendRow(colors: [Color], title: String) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: colors,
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
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var muscleTitle: String {
        guard let primary = targets.primary else { return "Unknown" }
        return primary.rawValue
    }

    private var muscleDetail: String {
        guard let primary = targets.primary else {
            return "Muscle group unknown. The figure stays unlit."
        }
        if primary == .cardio {
            return "This lift is cardio. There is no single muscle to light."
        }

        var parts: [String] = []
        parts.append("\(primary.rawValue) is highlighted \(primary.bodySite.voiceOverPhrase).")
        if let emphasis = targets.emphasis {
            parts.append("\(emphasis.rawValue) is the darker emphasized region.")
        }
        if !targets.secondary.isEmpty {
            parts.append("Also trains \(targets.joinedSecondaryNames).")
            let sides = secondarySidePhrase
            if !sides.isEmpty {
                parts.append(sides)
            }
        }
        return parts.joined(separator: " ")
    }

    private var secondarySidePhrase: String {
        let front = targets.secondary.filter { $0.isVisible(onFront: true) }.map(\.rawValue)
        let back = targets.secondary.filter { $0.isVisible(onFront: false) }.map(\.rawValue)
        var bits: [String] = []
        if !front.isEmpty {
            bits.append("\(list(front)) \(front.count == 1 ? "is" : "are") lit on the front")
        }
        if !back.isEmpty {
            bits.append("\(list(back)) \(back.count == 1 ? "is" : "are") lit on the back")
        }
        guard !bits.isEmpty else { return "" }
        return bits.joined(separator: "; ") + "."
    }

    private func list(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default:
            return names.dropLast().joined(separator: ", ") + ", and " + names.last!
        }
    }

    private var voiceOverSummary: String {
        guard let primary = targets.primary else {
            return "Muscle group unknown. No muscle is highlighted on the front or the back."
        }
        if primary == .cardio {
            return "This lift is cardio. No muscle is highlighted on the front or the back."
        }
        var sentence = "\(primary.rawValue) highlighted \(primary.bodySite.voiceOverPhrase)."
        if let emphasis = targets.emphasis {
            sentence += " Emphasized region: \(emphasis.rawValue), shown darker than the rest of the muscle."
        }
        if targets.secondary.isEmpty {
            sentence += " No secondary muscles."
        } else {
            sentence += " Secondary muscles: \(targets.joinedSecondaryNames)."
            let sides = secondarySidePhrase
            if !sides.isEmpty {
                sentence += " \(sides)"
            }
        }
        return sentence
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

    var isFront: Bool { self == .front }
}

/// Shared crop of the 864×1152 plates. Front and back use the same window so the pair stays one scale.
/// The horizontal window drops the empty side margins and keeps the full silhouette, including the hands.
/// Isolation lifts stay tightly framed on the primary. Compounds expand the vertical window to every lit mask.
private struct PlateCrop {
    static let sourceWidth: CGFloat = 864
    static let sourceHeight: CGFloat = 1152
    /// Source pixels. Body content sits inside x 233...630.
    static let originX: CGFloat = 208
    static let width: CGFloat = 448
    /// Extra source pixels above and below the union of lit masks.
    static let compoundMargin: CGFloat = 28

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

    /// Isolation lifts keep the tight primary (or emphasis) window.
    /// Compounds take the union of every lit group mask and the emphasis mask, plus a small margin.
    static func framing(_ targets: LiftMuscleTargets) -> PlateCrop {
        guard !targets.secondary.isEmpty else {
            return framing(targets.primary, emphasis: targets.emphasis)
        }

        var minY = CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude
        for group in targets.litGroups {
            guard let bounds = group.maskVerticalBounds else { continue }
            minY = min(minY, bounds.0)
            maxY = max(maxY, bounds.1)
        }
        if let emphasisBounds = targets.emphasis?.maskVerticalBounds {
            minY = min(minY, emphasisBounds.0)
            maxY = max(maxY, emphasisBounds.1)
        }
        guard minY < maxY else {
            return framing(targets.primary, emphasis: targets.emphasis)
        }

        let origin = max(0, minY - compoundMargin)
        let end = min(sourceHeight, maxY + compoundMargin)
        return PlateCrop(originY: origin, height: end - origin)
    }

    static func framing(_ muscle: MuscleGroup?, emphasis: MuscleEmphasis? = nil) -> PlateCrop {
        if let emphasis {
            return framing(emphasis: emphasis)
        }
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

    static func framing(emphasis: MuscleEmphasis) -> PlateCrop {
        let window: (CGFloat, CGFloat)
        switch emphasis {
        case .upperChest:
            window = (16, 430)
        case .midChest:
            window = (16, 500)
        case .lowerChest:
            window = (180, 500)
        case .upperBack:
            window = (16, 460)
        case .lats:
            window = (40, 560)
        case .lowerBack:
            window = (180, 640)
        case .frontShoulders, .sideShoulders, .rearShoulders:
            window = (16, 460)
        case .bicepsLongHead, .bicepsShortHead, .tricepsLongHead, .tricepsLateralHead:
            window = (40, 600)
        case .forearmFlexors, .forearmExtensors:
            window = (140, 640)
        case .upperAbs:
            window = (180, 560)
        case .lowerAbs, .obliques:
            window = (200, 640)
        case .gluteMax, .gluteMedius:
            window = (300, 760)
        case .gastrocnemius, .soleus:
            window = (560, 1120)
        case .neckFlexors, .neckExtensors:
            window = (16, 430)
        }
        return PlateCrop(originY: window.0, height: window.1 - window.0)
    }
}

/// Grayscale anatomical plate with primary, secondary, and emphasis regions recolored.
/// The plate and its masks share one crop, so the heat stays on the muscle.
private struct AnatomicalBodyFigure: View {
    var side: BodySide
    var targets: LiftMuscleTargets
    var highlighted: Bool

    private var crop: PlateCrop {
        PlateCrop.framing(targets)
    }

    private var baseName: String {
        "LiftBody\(side.assetSide)"
    }

    var body: some View {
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

            if highlighted {
                ForEach(secondaryMaskNames, id: \.self) { maskName in
                    heatOverlay(
                        maskName: maskName,
                        color: GymTheme.bodyHeatSecondary,
                        brightness: 0.04,
                        width: imageWidth,
                        height: imageHeight
                    )
                    .opacity(0.78)
                }

                if let primaryMask = maskName(for: targets.primary) {
                    heatOverlay(
                        maskName: primaryMask,
                        color: GymTheme.bodyHeat,
                        brightness: 0.10,
                        width: imageWidth,
                        height: imageHeight
                    )
                }

                if let emphasisMask = emphasisMaskName {
                    plateImage
                        .frame(width: imageWidth, height: imageHeight)
                        .colorMultiply(GymTheme.bodyHeatEmphasis)
                        .brightness(-0.02)
                        .contrast(1.05)
                        .mask {
                            Image(emphasisMask)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: imageWidth, height: imageHeight)
                        }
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

    private func heatOverlay(
        maskName: String,
        color: Color,
        brightness: Double,
        width: CGFloat,
        height: CGFloat
    ) -> some View {
        plateImage
            .frame(width: width, height: height)
            .colorMultiply(color)
            .brightness(brightness)
            .contrast(1.08)
            .mask {
                Image(maskName)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: width, height: height)
            }
    }

    private var secondaryMaskNames: [String] {
        targets.secondary.compactMap { maskName(for: $0) }
    }

    private func maskName(for group: MuscleGroup?) -> String? {
        guard let group, let asset = group.heatmapAssetName else { return nil }
        guard group.isVisible(onFront: side.isFront) else { return nil }
        return "LiftMask\(side.assetSide)\(asset)"
    }

    private var emphasisMaskName: String? {
        guard let emphasis = targets.emphasis,
              let asset = emphasis.heatmapAssetName(front: side.isFront)
        else { return nil }
        return "LiftMask\(side.assetSide)\(asset)"
    }

    private var plateImage: some View {
        Image(baseName)
            .resizable()
            .interpolation(.high)
    }
}

#Preview("Squat · quads and glutes") {
    LiftBodyHeatmapView(
        muscleGroup: .quadriceps,
        secondary: [.glutes, .hamstrings, .core]
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding(16)
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}

#Preview("Incline press · upper chest") {
    LiftBodyHeatmapView(
        muscleGroup: .chest,
        secondary: [.shoulders, .triceps],
        emphasis: .upperChest
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding(16)
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}

#Preview("Leg extension · primary only") {
    LiftBodyHeatmapView(muscleGroup: .quadriceps)
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(16)
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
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
    LiftBodyHeatmapView(
        muscleGroup: .quadriceps,
        secondary: [.glutes, .hamstrings, .core]
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding(16)
    .background(GymTheme.background)
    .environment(\.dynamicTypeSize, .accessibility3)
    .preferredColorScheme(.dark)
}
