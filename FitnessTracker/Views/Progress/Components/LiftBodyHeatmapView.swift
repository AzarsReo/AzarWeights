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
}

/// Front and back body drawn in SwiftUI, with one primary muscle lit for this lift.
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
        horizontalSizeClass == .regular ? 280 : 200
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
        HStack(alignment: .bottom, spacing: 16) {
            figureColumn(side: .front, lit: lightsFront)
            figureColumn(side: .back, lit: lightsBack)
        }
        .frame(maxWidth: horizontalSizeClass == .regular ? 360 : .infinity)
    }

    private func figureColumn(side: BodySide, lit: Bool) -> some View {
        VStack(spacing: 8) {
            DimensionalBodyFigure(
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
}

/// One posed figure. Gradients, rim light, and a ground shadow give depth without assets.
private struct DimensionalBodyFigure: View {
    var side: BodySide
    var highlighted: MuscleGroup?

    var body: some View {
        Canvas { context, size in
            BodyFigureRenderer.draw(
                context: &context,
                size: size,
                side: side,
                highlighted: highlighted
            )
        }
    }
}

private enum BodyFigureRenderer {
    static func draw(
        context: inout GraphicsContext,
        size: CGSize,
        side: BodySide,
        highlighted: MuscleGroup?
    ) {
        let unit = min(size.width / 100, size.height / 220)
        let drawing = CGSize(width: 100 * unit, height: 220 * unit)
        let origin = CGPoint(
            x: (size.width - drawing.width) / 2,
            y: (size.height - drawing.height) / 2
        )

        context.translateBy(x: origin.x, y: origin.y)

        drawGroundShadow(context: &context, unit: unit)

        let silhouette = silhouettePath(unit: unit)
        fillDimensional(
            context: &context,
            path: silhouette,
            unit: unit,
            highlight: GymTheme.bodyHighlight,
            mid: GymTheme.bodyNeutral,
            shade: GymTheme.bodyShade
        )

        context.drawLayer { layer in
            layer.clip(to: silhouette)
            drawMuscles(
                context: &layer,
                unit: unit,
                side: side,
                highlighted: highlighted,
                silhouette: silhouette
            )
            drawSideShade(context: &layer, unit: unit)
            drawRimLight(context: &layer, unit: unit)
            drawHeadVolume(context: &layer, unit: unit)
            drawOrientationMarks(context: &layer, unit: unit, side: side)
        }

        context.stroke(
            silhouette,
            with: .color(GymTheme.bodyOutline),
            lineWidth: max(1, 1.2 * unit)
        )
    }

    private static func drawGroundShadow(context: inout GraphicsContext, unit: CGFloat) {
        let shadow = Path(ellipseIn: CGRect(
            x: 22 * unit,
            y: 208 * unit,
            width: 56 * unit,
            height: 10 * unit
        ))
        context.fill(shadow, with: .color(GymTheme.bodyShadow))
    }

    /// One outer contour. Parts overlap at the joints, then union so the stroke is a single person.
    private static func silhouettePath(unit: CGFloat) -> Path {
        let parts = [
            headPath(unit: unit),
            neckColumnPath(unit: unit),
            torsoPath(unit: unit),
            armPath(left: true, unit: unit),
            armPath(left: false, unit: unit),
            handPath(left: true, unit: unit),
            handPath(left: false, unit: unit),
            legPath(left: true, unit: unit),
            legPath(left: false, unit: unit),
            footPath(left: true, unit: unit),
            footPath(left: false, unit: unit)
        ]
        return parts.dropFirst().reduce(parts[0]) { $0.union($1) }
    }

    private static func headPath(unit: CGFloat) -> Path {
        Path(ellipseIn: rect(38, 3, 24, 26, unit: unit))
    }

    private static func neckColumnPath(unit: CGFloat) -> Path {
        Path(roundedRect: rect(44, 24, 12, 18, unit: unit), cornerSize: CGSize(width: 5 * unit, height: 5 * unit))
    }

    private static func torsoPath(unit: CGFloat) -> Path {
        var path = Path()
        path.move(to: point(30, 42, unit: unit))
        path.addQuadCurve(to: point(28, 68, unit: unit), control: point(26, 52, unit: unit))
        path.addQuadCurve(to: point(33, 104, unit: unit), control: point(26, 88, unit: unit))
        path.addQuadCurve(to: point(34, 122, unit: unit), control: point(32, 114, unit: unit))
        path.addQuadCurve(to: point(50, 128, unit: unit), control: point(40, 130, unit: unit))
        path.addQuadCurve(to: point(66, 122, unit: unit), control: point(60, 130, unit: unit))
        path.addQuadCurve(to: point(67, 104, unit: unit), control: point(68, 114, unit: unit))
        path.addQuadCurve(to: point(72, 68, unit: unit), control: point(74, 88, unit: unit))
        path.addQuadCurve(to: point(70, 42, unit: unit), control: point(74, 52, unit: unit))
        path.addQuadCurve(to: point(50, 38, unit: unit), control: point(62, 36, unit: unit))
        path.addQuadCurve(to: point(30, 42, unit: unit), control: point(38, 36, unit: unit))
        path.closeSubpath()
        return path
    }

    private static func armPath(left: Bool, unit: CGFloat) -> Path {
        let sign: CGFloat = left ? -1 : 1
        func x(_ distance: CGFloat) -> CGFloat { 50 + sign * distance }
        var path = Path()
        // Root starts inside the shoulder so the arm joins the torso with no gap.
        path.move(to: point(x(14), 42, unit: unit))
        path.addQuadCurve(to: point(x(30), 54, unit: unit), control: point(x(26), 40, unit: unit))
        path.addQuadCurve(to: point(x(33), 78, unit: unit), control: point(x(35), 66, unit: unit))
        path.addQuadCurve(to: point(x(31), 110, unit: unit), control: point(x(35), 94, unit: unit))
        path.addLine(to: point(x(22), 112, unit: unit))
        path.addQuadCurve(to: point(x(22), 78, unit: unit), control: point(x(20), 94, unit: unit))
        path.addQuadCurve(to: point(x(20), 56, unit: unit), control: point(x(22), 66, unit: unit))
        path.addQuadCurve(to: point(x(14), 48, unit: unit), control: point(x(18), 50, unit: unit))
        path.closeSubpath()
        return path
    }

    private static func handPath(left: Bool, unit: CGFloat) -> Path {
        let sign: CGFloat = left ? -1 : 1
        let centerX = 50 + sign * 26.5
        return Path(ellipseIn: rect(centerX - 5.5, 108, 11, 12, unit: unit))
    }

    private static func legPath(left: Bool, unit: CGFloat) -> Path {
        let sign: CGFloat = left ? -1 : 1
        func x(_ distance: CGFloat) -> CGFloat { 50 + sign * distance }
        var path = Path()
        // Hip root sits inside the pelvis so the thigh is not a detached column.
        path.move(to: point(x(4), 118, unit: unit))
        path.addQuadCurve(to: point(x(16), 136, unit: unit), control: point(x(16), 122, unit: unit))
        path.addQuadCurve(to: point(x(15), 164, unit: unit), control: point(x(18), 150, unit: unit))
        path.addQuadCurve(to: point(x(14), 198, unit: unit), control: point(x(17), 182, unit: unit))
        path.addLine(to: point(x(5), 200, unit: unit))
        path.addQuadCurve(to: point(x(4), 164, unit: unit), control: point(x(3), 182, unit: unit))
        path.addQuadCurve(to: point(x(3), 136, unit: unit), control: point(x(2), 150, unit: unit))
        path.addQuadCurve(to: point(x(4), 118, unit: unit), control: point(x(2), 124, unit: unit))
        path.closeSubpath()
        return path
    }

    private static func footPath(left: Bool, unit: CGFloat) -> Path {
        let originX: CGFloat = left ? 32 : 52
        var path = Path()
        path.addEllipse(in: rect(originX, 196, 16, 10, unit: unit))
        // Slight outward toe so the feet read as feet, not ankle caps.
        let toeX: CGFloat = left ? 30 : 58
        path.addEllipse(in: rect(toeX, 198, 8, 8, unit: unit))
        return path
    }

    private static func drawMuscles(
        context: inout GraphicsContext,
        unit: CGFloat,
        side: BodySide,
        highlighted: MuscleGroup?,
        silhouette: Path
    ) {
        let regions = muscleRegions(side: side, unit: unit)
        for region in regions {
            let isLit = highlighted == region.group
            context.drawLayer { muscleLayer in
                muscleLayer.clip(to: silhouette)
                muscleLayer.clip(to: region.path)
                fillDimensional(
                    context: &muscleLayer,
                    path: region.path,
                    unit: unit,
                    highlight: isLit ? GymTheme.bodyHeatHighlight : GymTheme.bodyHighlight,
                    mid: isLit ? GymTheme.bodyHeat : GymTheme.bodyNeutral,
                    shade: isLit ? GymTheme.bodyHeatShade : GymTheme.bodyShade
                )
            }
            if isLit {
                context.drawLayer { strokeLayer in
                    strokeLayer.clip(to: silhouette)
                    strokeLayer.stroke(
                        region.path,
                        with: .color(GymTheme.bodyHeatHighlight),
                        lineWidth: max(1.2, 1.6 * unit)
                    )
                }
            }
        }
    }

    private static func muscleRegions(side: BodySide, unit: CGFloat) -> [(group: MuscleGroup, path: Path)] {
        switch side {
        case .front:
            return [
                (.neck, neckPath(unit: unit)),
                (.shoulders, shouldersPath(unit: unit)),
                (.chest, chestPath(unit: unit)),
                (.biceps, bicepsPath(unit: unit)),
                (.forearms, forearmsPath(unit: unit)),
                (.core, corePath(unit: unit)),
                (.quadriceps, quadsPath(unit: unit)),
                (.calves, calvesPath(front: true, unit: unit))
            ]
        case .back:
            return [
                (.neck, neckPath(unit: unit)),
                (.shoulders, shouldersPath(unit: unit)),
                (.back, backPath(unit: unit)),
                (.triceps, tricepsPath(unit: unit)),
                (.forearms, forearmsPath(unit: unit)),
                (.glutes, glutesPath(unit: unit)),
                (.hamstrings, hamstringsPath(unit: unit)),
                (.calves, calvesPath(front: false, unit: unit))
            ]
        }
    }

    private static func neckPath(unit: CGFloat) -> Path {
        var path = Path()
        path.addRoundedRect(
            in: rect(44, 26, 12, 16, unit: unit),
            cornerSize: CGSize(width: 5 * unit, height: 5 * unit)
        )
        // Traps flare onto the upper chest/back so the neck is not a floating joint.
        path.addEllipse(in: rect(38, 38, 24, 10, unit: unit))
        return path
    }

    private static func shouldersPath(unit: CGFloat) -> Path {
        var path = Path()
        // Deltoid caps sit on the shoulder join, overlapping torso and upper arm.
        path.addEllipse(in: rect(24, 40, 16, 14, unit: unit))
        path.addEllipse(in: rect(60, 40, 16, 14, unit: unit))
        return path
    }

    private static func chestPath(unit: CGFloat) -> Path {
        var path = Path()
        path.addEllipse(in: rect(33, 50, 16, 18, unit: unit))
        path.addEllipse(in: rect(51, 50, 16, 18, unit: unit))
        return path
    }

    private static func bicepsPath(unit: CGFloat) -> Path {
        var path = Path()
        // Front of the upper arm, inset toward the torso.
        path.addEllipse(in: rect(19, 56, 11, 20, unit: unit))
        path.addEllipse(in: rect(70, 56, 11, 20, unit: unit))
        return path
    }

    private static func tricepsPath(unit: CGFloat) -> Path {
        var path = Path()
        // Back of the upper arm: longer and more lateral than the biceps.
        path.addEllipse(in: rect(16, 54, 12, 24, unit: unit))
        path.addEllipse(in: rect(72, 54, 12, 24, unit: unit))
        return path
    }

    private static func forearmsPath(unit: CGFloat) -> Path {
        var path = Path()
        path.addEllipse(in: rect(17, 80, 11, 26, unit: unit))
        path.addEllipse(in: rect(72, 80, 11, 26, unit: unit))
        return path
    }

    private static func corePath(unit: CGFloat) -> Path {
        Path(roundedRect: rect(38, 70, 24, 34, unit: unit), cornerSize: CGSize(width: 8 * unit, height: 8 * unit))
    }

    private static func backPath(unit: CGFloat) -> Path {
        var path = Path()
        path.move(to: point(36, 50, unit: unit))
        path.addQuadCurve(to: point(34, 96, unit: unit), control: point(28, 72, unit: unit))
        path.addQuadCurve(to: point(50, 104, unit: unit), control: point(40, 104, unit: unit))
        path.addQuadCurve(to: point(66, 96, unit: unit), control: point(60, 104, unit: unit))
        path.addQuadCurve(to: point(64, 50, unit: unit), control: point(72, 72, unit: unit))
        path.addQuadCurve(to: point(50, 46, unit: unit), control: point(58, 44, unit: unit))
        path.closeSubpath()
        return path
    }

    private static func quadsPath(unit: CGFloat) -> Path {
        var path = Path()
        // Thighs only, below the hip crease.
        path.addEllipse(in: rect(35, 130, 12, 32, unit: unit))
        path.addEllipse(in: rect(53, 130, 12, 32, unit: unit))
        return path
    }

    private static func hamstringsPath(unit: CGFloat) -> Path {
        var path = Path()
        path.addEllipse(in: rect(35, 132, 12, 30, unit: unit))
        path.addEllipse(in: rect(53, 132, 12, 30, unit: unit))
        return path
    }

    private static func glutesPath(unit: CGFloat) -> Path {
        var path = Path()
        path.addEllipse(in: rect(34, 110, 16, 16, unit: unit))
        path.addEllipse(in: rect(50, 110, 16, 16, unit: unit))
        return path
    }

    private static func calvesPath(front: Bool, unit: CGFloat) -> Path {
        let y: CGFloat = front ? 168 : 166
        var path = Path()
        // Full lower-leg mass, not a sliver.
        path.addEllipse(in: rect(35, y, 12, 28, unit: unit))
        path.addEllipse(in: rect(53, y, 12, 28, unit: unit))
        return path
    }

    private static func fillDimensional(
        context: inout GraphicsContext,
        path: Path,
        unit: CGFloat,
        highlight: Color,
        mid: Color,
        shade: Color
    ) {
        context.fill(
            path,
            with: .linearGradient(
                Gradient(colors: [highlight, mid, shade]),
                startPoint: point(28, 20, unit: unit),
                endPoint: point(78, 190, unit: unit)
            )
        )
    }

    /// Darkens the trailing edge so the torso and limbs read as cylinders.
    private static func drawSideShade(context: inout GraphicsContext, unit: CGFloat) {
        let shade = Path(CGRect(x: 58 * unit, y: 0, width: 42 * unit, height: 220 * unit))
        context.fill(
            shade,
            with: .linearGradient(
                Gradient(colors: [Color.clear, GymTheme.bodyShade.opacity(0.45)]),
                startPoint: point(58, 0, unit: unit),
                endPoint: point(92, 0, unit: unit)
            )
        )
    }

    /// Spherical shading on the head so it reads as a volume, not a disc.
    private static func drawHeadVolume(context: inout GraphicsContext, unit: CGFloat) {
        let head = headPath(unit: unit)
        context.fill(
            head,
            with: .radialGradient(
                Gradient(colors: [
                    GymTheme.bodyHighlight.opacity(0.7),
                    GymTheme.bodyNeutral.opacity(0.15),
                    GymTheme.bodyShade.opacity(0.55)
                ]),
                center: point(44, 12, unit: unit),
                startRadius: 0,
                endRadius: 18 * unit
            )
        )
    }

    /// Front navel and back spine keep the two figures distinct when nothing is lit.
    private static func drawOrientationMarks(context: inout GraphicsContext, unit: CGFloat, side: BodySide) {
        switch side {
        case .front:
            let navel = Path(ellipseIn: rect(48.5, 92, 3, 4, unit: unit))
            context.fill(navel, with: .color(GymTheme.bodyShade.opacity(0.7)))
        case .back:
            var spine = Path()
            spine.move(to: point(50, 48, unit: unit))
            spine.addLine(to: point(50, 104, unit: unit))
            context.stroke(
                spine,
                with: .color(GymTheme.bodyShade.opacity(0.65)),
                lineWidth: max(1, 1.1 * unit)
            )
        }
    }

    /// Soft key light from the upper left.
    private static func drawRimLight(context: inout GraphicsContext, unit: CGFloat) {
        let light = Path(ellipseIn: rect(18, 8, 36, 90, unit: unit))
        context.fill(
            light,
            with: .radialGradient(
                Gradient(colors: [GymTheme.bodyHighlight.opacity(0.35), Color.clear]),
                center: point(32, 36, unit: unit),
                startRadius: 0,
                endRadius: 48 * unit
            )
        )
    }

    private static func point(_ x: CGFloat, _ y: CGFloat, unit: CGFloat) -> CGPoint {
        CGPoint(x: x * unit, y: y * unit)
    }

    private static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, unit: CGFloat) -> CGRect {
        CGRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit)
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
