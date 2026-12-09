import SwiftUI

/// Shared dark gym-friendly tokens used across MVP screens.
/// Mapped onto the shared brand palette in `Theme.swift`
/// (black background, grey cards, light-blue accent).
enum GymTheme {
    static let background    = Color.appBackground
    static let card          = Color.cardDarkGrey
    static let cardElevated  = Color.surfaceElevated
    static let accent        = Color.brandAccent      // fill behind white labels
    static let warning       = Color.statusGold
    static let danger        = Color.statusRed
    static let info          = Color.macroProtein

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

/// Subtle Azar Arc trademark watermark shown on app screens.
struct AzarArcWatermark: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("Azar Arc")
                .font(.system(size: 11, weight: .bold))
                .tracking(0.9)
            Text("™")
                .font(.system(size: 7, weight: .bold))
                .baselineOffset(3)
        }
        .foregroundStyle(Color.white.opacity(0.22))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct AzarArcWatermarkModifier: ViewModifier {
    var aboveTabBar: Bool = false

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottomTrailing) {
            AzarArcWatermark()
                .padding(.trailing, 12)
                .padding(.bottom, aboveTabBar ? 54 : 10)
        }
    }
}

extension View {
    /// Overlays a small Azar Arc™ watermark in the bottom-trailing corner.
    func azarArcWatermark(aboveTabBar: Bool = false) -> some View {
        modifier(AzarArcWatermarkModifier(aboveTabBar: aboveTabBar))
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
