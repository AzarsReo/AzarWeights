import SwiftUI

/// Shared dark gym-friendly tokens used across MVP screens.
/// Mapped onto the shared brand palette in `Theme.swift`
/// (black background, grey cards, light-blue accent).
enum GymTheme {
    static let background    = Color.appBackground
    static let card          = Color.cardDarkGrey
    static let cardElevated  = Color.surfaceElevated
    static let mediaFrameFill = Color.mediaFrameFill
    static let mediaWell     = Color.mediaWell
    static let mediaFrameBorder = Color.mediaFrameBorder
    static let mediaCaption  = Color.mediaCaption
    static let mediaKindLabel = Color.mediaKindLabel
    static let accent        = Color.brandAccent      // fill behind white labels
    static let warning       = Color.statusGold
    static let danger        = Color.statusRed
    static let info          = Color.macroProtein

    // MARK: - Body heatmap (lift detail). Heat is always paired with the muscle name.
    static let bodyNeutral   = Color.bodyMuscleNeutral
    static let bodyHighlight = Color.bodyMuscleHighlight
    static let bodyShade     = Color.bodyMuscleShade
    static let bodyOutline   = Color.bodyOutline
    static let bodyShadow    = Color.bodyGroundShadow
    static let bodyHeat      = Color.bodyHeat
    static let bodyHeatHighlight = Color.bodyHeatHighlight
    static let bodyHeatShade = Color.bodyHeatShade
    static let bodyHeatSecondary = Color.bodyHeatSecondary
    static let bodyHeatEmphasis = Color.bodyHeatEmphasis
    static let bodyPlate     = Color.bodyPlate

    // MARK: - Gradient helpers
    /// Primary interactive gradient used on buttons, pill badges, and highlights.
    static let accentGradient = LinearGradient(
        colors: [
            Color(red: 0.25, green: 0.72, blue: 0.98),   // brandAccent
            Color(red: 0.18, green: 0.55, blue: 0.88)    // deeper sky-blue
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Subtle card shimmer for elevated surfaces.
    static let cardGradient = LinearGradient(
        colors: [
            Color(red: 0.15, green: 0.15, blue: 0.18),
            Color(red: 0.11, green: 0.11, blue: 0.13)
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    // MARK: - Semantic status
    static func statusColor(_ status: ProgressStatus) -> Color {
        switch status {
        case .gettingStronger:  return accent
        case .buildingCapacity: return info
        case .plateauing:       return warning
        case .confirmedPlateau: return warning
        case .takingADip:       return danger
        case .insufficientData: return .secondary
        }
    }

    static func sessionMarker(_ status: SessionStatus) -> Color {
        switch status {
        case .completed:  return accent
        case .inProgress: return info
        case .skipped:    return .secondary
        }
    }
}

/// Zoomed Y domains for strength trends so small changes are readable.
/// Skill note: truncated axes must be labeled — callers should show a “zoomed” caption.
enum GymChartScale {
    /// Domain padded around the data. Does not force a zero baseline.
    static func zoomedDomain(values: [Double], paddingFraction: Double = 0.15) -> ClosedRange<Double>? {
        let finite = values.filter(\.isFinite)
        guard let rawMin = finite.min(), let rawMax = finite.max() else { return nil }

        if rawMin == rawMax {
            let pad = max(abs(rawMin) * 0.08, rawMin >= 1000 ? 250 : 5)
            let lower = max(0, rawMin - pad)
            return lower...(rawMax + pad)
        }

        let span = rawMax - rawMin
        // Prefer at least a “thousand-ish” window for large volume, else ~15% pad.
        let pad = max(span * paddingFraction, rawMax >= 1000 ? min(span * 0.5, 1000) : 5)
        let lower = max(0, rawMin - pad)
        let upper = rawMax + pad
        guard upper > lower else { return nil }
        return lower...upper
    }
}

/// Colorblind-safe chart tokens (IBM palette) for Progress visualizations.
/// Prefer these over red/green pairs; always pair color with labels or shapes.
enum GymChartPalette {
    static let blue = Color(red: 0.39, green: 0.56, blue: 1.0)       // #648FFF
    static let purple = Color(red: 0.47, green: 0.37, blue: 0.94)    // #785EF0
    static let magenta = Color(red: 0.86, green: 0.15, blue: 0.50)   // #DC267F
    static let orange = Color(red: 0.996, green: 0.38, blue: 0.0)    // #FE6100
    static let yellow = Color(red: 1.0, green: 0.69, blue: 0.0)      // #FFB000

    static let primary = blue
    static let secondary = purple
    static let tertiary = orange
    static let emphasis = yellow
    static let alert = magenta

    static let grid = Color.white.opacity(0.08)
    static let axis = Color.secondary

    /// Single-hue sequential scale for heatmaps / volume intensity (colorblind-safe).
    static func volumeFill(intensity: Double) -> Color {
        let t = min(1, max(0, intensity))
        return blue.opacity(0.12 + t * 0.78)
    }
}

/// Page widths and margins. Phone stays full width; iPad and landscape stop stretching a phone column.
enum GymLayout {
    /// Cards and dashboards. Uses the width without running edge to edge.
    static let dashboardMaxWidth: CGFloat = 880
    /// Body copy, about 65 characters at the body size.
    static let readableMaxWidth: CGFloat = 640
    /// Month grid. Seven columns stay close to square.
    static let calendarMaxWidth: CGFloat = 720

    /// Page inset. 16 on the phone, 32 when the size class is regular.
    static func margin(horizontalSizeClass: UserInterfaceSizeClass?) -> CGFloat {
        horizontalSizeClass == .regular ? 32 : 16
    }

    /// Opened progress photo or video. 8pt scale, same 16pt card radius as the rest of the gym UI.
    enum MediaViewer {
        /// Outer mat. Matches dashboard cards.
        static let frameCornerRadius: CGFloat = 16
        /// Inner well. Tighter than the mat so the frame reads as a border, not a second card.
        static let wellCornerRadius: CGFloat = 8
        /// Mat around the well.
        static let framePadding: CGFloat = 8
        /// Sheet inset on a compact width.
        static let pageInsetCompact: CGFloat = 16
        /// Sheet inset on a regular width.
        static let pageInsetRegular: CGFloat = 24
        /// Gap between the well and the caption plate.
        static let captionSpacing: CGFloat = 8
        /// Caption plate horizontal inset.
        static let captionInset: CGFloat = 8
        /// Caption plate bottom inset.
        static let captionBottom: CGFloat = 8
        /// Vertical padding around the framed keepsake.
        static let stagePadding: CGFloat = 16
        /// Hairline on the mat.
        static let borderWidth: CGFloat = 1
        /// Phone and iPad keep the keepsake from stretching edge to edge.
        static let maxContentWidth: CGFloat = readableMaxWidth
        static let zoomMin: CGFloat = 1
        static let zoomMax: CGFloat = 4
        static let zoomDoubleTap: CGFloat = 2
        /// VoiceOver zoom step.
        static let zoomStep: CGFloat = 0.5
        /// Close and Delete stay at the 44pt minimum.
        static let controlMinSize: CGFloat = 44
        /// VoiceOver pan nudge while zoomed, in points.
        static let panStep: CGFloat = 48
    }

    /// Day-sheet strip of progress photos and videos. 88pt tiles stay above the 44pt tap floor.
    enum MediaStrip {
        static let thumbnailSize: CGFloat = 88
        static let thumbnailCorner: CGFloat = 16
        static let thumbnailSpacing: CGFloat = 8
        static let playBadgeInset: CGFloat = 8
        static let savingOverlayOpacity: Double = 0.45
    }

    /// Dense set-logging chrome on `ActiveSessionView`. Sharper than dashboard cards so rows read as tools, not soft panels.
    enum Logging {
        /// Metric fields and Log / RPE chrome. Squarer than 10–16pt dashboard radii.
        static let fieldCornerRadius: CGFloat = 6
        static let controlCornerRadius: CGFloat = 6
        /// Stack spacing inside one set row (header → ghost → controls).
        static let rowSpacing: CGFloat = 6
        /// Gap between weight / reps / RPE / Log.
        static let controlSpacing: CGFloat = 8
        static let rowVerticalPadding: CGFloat = 2
        /// Keep 44pt targets; visual density comes from spacing and type, not shrinking hit areas.
        static let fieldMinHeight: CGFloat = 44
        static let rowInsets = EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12)
    }
}

enum WeekdayLabel {
    static func name(_ weekday: Int) -> String {
        let symbols = Calendar.current.weekdaySymbols
        guard weekday >= 1, weekday <= 7 else { return "" }
        return symbols[weekday - 1]
    }

    static func short(_ weekday: Int) -> String {
        let symbols = Calendar.current.shortWeekdaySymbols
        guard weekday >= 1, weekday <= 7 else { return "" }
        return symbols[weekday - 1]
    }
}

enum CardioFormat {
    static func minutesLabel(_ totalSeconds: Int) -> String {
        let minutes = max(0, totalSeconds / 60)
        return minutes == 1 ? "1 min" : "\(minutes) min"
    }

    static func setLabel(minutes: Int) -> String {
        minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }
}

enum SetLogFormat {
    static func line(for set: SetLog, weightUnit: WeightUnit) -> String {
        if set.hasLoggedDuration {
            return "Set \(set.setNumber) · \(CardioFormat.minutesLabel(set.durationSeconds ?? 0))"
        }
        var line = String(
            format: "Set %d · %.0f %@ × %d",
            set.setNumber,
            set.unit.convert(set.weight, to: weightUnit),
            weightUnit.abbreviation,
            set.reps
        )
        if set.isDropset {
            line += " · Drop"
        }
        if let rpe = set.rpe, (1...10).contains(rpe) {
            line += " · RPE \(rpe)"
        }
        return line
    }
}

enum DurationFormat {
    static func string(from interval: TimeInterval) -> String {
        let total = Int(interval)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - BounceButtonStyle
/// Press feedback for a control state change: 100ms ease-out, scale 0.97, no overshoot.
/// Apply with `.buttonStyle(BounceButtonStyle())` on any button.
/// Reduce Motion skips the scale.
struct BounceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(configuration: configuration)
    }

    private struct PressedLabel: View {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let configuration: ButtonStyleConfiguration

        var body: some View {
            configuration.label
                .scaleEffect(reduceMotion || !configuration.isPressed ? 1 : GymMotion.pressScale)
                .animation(reduceMotion ? nil : GymMotion.press, value: configuration.isPressed)
        }
    }
}

/// Small Azar Arc trademark, used only on Home. Inset so it stays off every screen edge.
struct AzarArcWatermark: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("Azar Arc")
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.4)
            Text("™")
                .font(.system(size: 5, weight: .semibold))
                .baselineOffset(2)
        }
        .foregroundStyle(Color.white.opacity(0.22))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct AzarArcWatermarkModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottomTrailing) {
            AzarArcWatermark()
                .padding(.trailing, 24)
                .padding(.bottom, 24)
        }
    }
}

extension View {
    /// Home-only Azar Arc™ mark, held 24pt inside the trailing and bottom edges.
    func azarArcWatermark() -> some View {
        modifier(AzarArcWatermarkModifier())
    }

    /// Centers a column so a phone layout does not stretch across iPad or landscape.
    func gymColumn(maxWidth: CGFloat = GymLayout.dashboardMaxWidth) -> some View {
        frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }

    /// Keeps vertical scrolling enabled with a visible indicator on lists and scroll views.
    func gymVerticalScroll() -> some View {
        scrollDisabled(false)
            .scrollIndicators(.visible, axes: .vertical)
            // Prefer automatic bounce — basedOnSize can under-measure nested List content and feel stuck.
            .scrollBounceBehavior(.automatic)
    }

    /// Scrolls sheet content before the sheet resizes, and shows the drag handle.
    func gymScrollingSheet() -> some View {
        presentationContentInteraction(.scrolls)
            .presentationDragIndicator(.visible)
    }

    /// Standard wheel height for compact pickers embedded in forms and lists.
    func gymWheelHeight(_ height: CGFloat = 120) -> some View {
        frame(maxWidth: .infinity)
            .frame(height: height)
            .clipped()
    }

    /// Explains a failed `ModelContext.save()` and clears the message when dismissed.
    func saveFailureAlert(_ message: Binding<String?>) -> some View {
        alert(
            "Couldn't save",
            isPresented: Binding(
                get: { message.wrappedValue != nil },
                set: { if !$0 { message.wrappedValue = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? ModelSave.failureMessage)
        }
    }
}

/// Inset page column: size-class margin, then a max width so wide screens stay readable.
struct GymPage<Content: View>: View {
    var maxWidth: CGFloat
    var alignment: Alignment
    @ViewBuilder var content: () -> Content
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        maxWidth: CGFloat = GymLayout.dashboardMaxWidth,
        alignment: Alignment = .top,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.maxWidth = maxWidth
        self.alignment = alignment
        self.content = content
    }

    var body: some View {
        content()
            .padding(GymLayout.margin(horizontalSizeClass: horizontalSizeClass))
            .frame(maxWidth: maxWidth, alignment: alignment)
            .frame(maxWidth: .infinity, alignment: alignment)
    }
}

/// Integer value chosen with a scrollable wheel (sets, reps, and similar).
struct GymIntWheelPicker: View {
    var title: String
    @Binding var value: Int
    var range: ClosedRange<Int>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Picker(title, selection: $value) {
                ForEach(Array(range), id: \.self) { option in
                    Text("\(option)").tag(option)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .gymWheelHeight()
            .accessibilityLabel(title)
            .accessibilityValue("\(value)")
        }
    }
}

// MARK: - Motion

/// Purposeful timings. Entrances ease out, exits ease in, travel eases in-out.
/// None of these overshoot, and none of them loop.
enum GymMotion {
    static let pressScale: CGFloat = 0.97
    static let emphasisScale: CGFloat = 0.96

    /// Button press. Micro interaction, 100ms.
    static let press = Animation.easeOut(duration: 0.1)
    /// Set logged or session finished. 200ms.
    static let emphasis = Animation.easeOut(duration: 0.2)
    /// Onboarding step insertion and the root handoff. 250ms.
    static let entrance = Animation.easeOut(duration: 0.25)
    /// Onboarding step removal. 200ms, under the 300ms step budget.
    static let exit = Animation.easeIn(duration: 0.2)
    /// Moving between onboarding steps. 250ms.
    static let travel = Animation.easeInOut(duration: 0.25)
    /// Reduce Motion: no offset, no duration.
    static let reduced = Animation.linear(duration: 0)
}

/// One-shot emphasis when a view appears because state changed.
/// Opacity and a small scale share one ease-out. Reduce Motion shows the final state immediately.
private struct AppearEmphasis: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var emphasized = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(reduceMotion || emphasized ? 1 : GymMotion.emphasisScale)
            .opacity(reduceMotion || emphasized ? 1 : 0)
            .animation(reduceMotion ? nil : GymMotion.emphasis, value: emphasized)
            .task {
                guard !reduceMotion, !emphasized else { return }
                // Let the resting state paint, then ease into the logged/finished state once.
                await Task.yield()
                emphasized = true
            }
    }
}

extension View {
    /// Short ease-out emphasis for a state change such as a logged set or a finished session.
    func emphasizeOnAppear() -> some View {
        modifier(AppearEmphasis())
    }
}
