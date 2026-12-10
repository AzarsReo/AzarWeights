import SwiftUI
import SwiftData

/// Collapsible drawer of the 6 baseline starter templates.
struct StarterTemplatesDrawer: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var templates: [WorkoutTemplate]
    @Binding var isExpanded: Bool
    var onSelect: (WorkoutTemplate) -> Void
    var onCreateSplit: () -> Void
    /// Height of the workouts screen. Caps the expanded strip so it stays a compact shelf.
    var viewportHeight: CGFloat = 0

    /// Compact shelf — not half the screen. Vertical ScrollView was stretching to maxHeight before.
    private var expandedHeightLimit: CGFloat {
        let fromViewport = viewportHeight > 0 ? viewportHeight * 0.28 : 160
        return min(168, max(120, fromViewport))
    }

    private var cardMinWidth: CGFloat {
        horizontalSizeClass == .regular ? 180 : 148
    }

    private var cardMaxWidth: CGFloat {
        horizontalSizeClass == .regular ? 240 : 188
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader

            if isExpanded {
                templateStrip
                    .frame(maxHeight: expandedHeightLimit, alignment: .top)
                    .clipped()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 16)
                .fill(GymTheme.card)
                .shadow(color: .black.opacity(0.3), radius: 8, y: -3)
                .ignoresSafeArea(edges: .bottom)
        )
        .animation(reduceMotion ? GymMotion.reduced : GymMotion.travel, value: isExpanded)
    }

    private var drawerHeader: some View {
        Button {
            withAnimation(reduceMotion ? GymMotion.reduced : GymMotion.travel) {
                isExpanded.toggle()
            }
        } label: {
            VStack(spacing: 6) {
                Capsule()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 36, height: 4)
                    .padding(.top, 8)

                HStack(spacing: 8) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.subheadline)
                        .accessibilityHidden(true)
                    Text(isExpanded ? "Hide Starters" : "Browse Starters")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isExpanded ? "Hide Starters" : "Browse Starters")
        .simultaneousGesture(drawerDrag)
    }

    private var drawerDrag: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                // Direction lock: vertical pull opens/closes; ignore mostly-horizontal pans (page swipe / strip scroll).
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                if value.translation.height < -36 {
                    withAnimation(reduceMotion ? GymMotion.reduced : GymMotion.travel) {
                        isExpanded = true
                    }
                } else if value.translation.height > 36 {
                    withAnimation(reduceMotion ? GymMotion.reduced : GymMotion.travel) {
                        isExpanded = false
                    }
                }
            }
    }

    private var templateStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(templates, id: \.id) { template in
                    starterCard(template)
                }
                createSplitCard
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
        .fixedSize(horizontal: false, vertical: true)
        .simultaneousGesture(drawerDrag)
    }

    private func starterCard(_ template: WorkoutTemplate) -> some View {
        Button {
            onSelect(template)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(template.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading)
                Text("\(template.orderedExercises.count) lifts")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text("Use as starting point")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(GymTheme.accent)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minWidth: cardMinWidth, maxWidth: cardMaxWidth, minHeight: 44, alignment: .leading)
            .background(GymTheme.cardElevated, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(template.name), \(template.orderedExercises.count) lifts, Use as starting point")
    }

    private var createSplitCard: some View {
        Button {
            onCreateSplit()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(GymTheme.accent)
                    .accessibilityHidden(true)
                Text("Create Your Own Split")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("Build a personal routine")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minWidth: cardMinWidth, maxWidth: cardMaxWidth, minHeight: 44, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(GymTheme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6]))
            )
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Create Your Own Split, Build a personal routine")
    }
}

#Preview {
    StarterTemplatesDrawer(templates: [], isExpanded: .constant(true), onSelect: { _ in }, onCreateSplit: {})
        .preferredColorScheme(.dark)
}
