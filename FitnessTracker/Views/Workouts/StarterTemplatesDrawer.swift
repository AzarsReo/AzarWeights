import SwiftUI
import SwiftData

/// Collapsible drawer of the 6 baseline starter templates.
struct StarterTemplatesDrawer: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var templates: [WorkoutTemplate]
    @Binding var isExpanded: Bool
    var onSelect: (WorkoutTemplate) -> Void
    var onCreateSplit: () -> Void
    /// Height of the workouts screen. Caps the expanded strip so the handle stays
    /// on screen and starter cards scroll instead of covering the list.
    var viewportHeight: CGFloat = 0

    private var expandedHeightLimit: CGFloat? {
        guard viewportHeight > 0 else { return nil }
        return max(44, viewportHeight * 0.5)
    }

    private var cardMinWidth: CGFloat {
        horizontalSizeClass == .regular ? 200 : 160
    }

    private var cardMaxWidth: CGFloat {
        horizontalSizeClass == .regular ? 280 : 220
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader

            if isExpanded {
                ViewThatFits(in: .vertical) {
                    templateStrip
                        .simultaneousGesture(drawerDrag)
                    ScrollView(.vertical, showsIndicators: true) {
                        templateStrip
                    }
                }
                .frame(maxHeight: expandedHeightLimit, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 20)
                .fill(GymTheme.card)
                .shadow(color: .black.opacity(0.35), radius: 12, y: -4)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private var drawerHeader: some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isExpanded.toggle()
            }
        } label: {
            VStack(spacing: 0) {
                Capsule()
                    .fill(Color.secondary.opacity(0.4))
                    .frame(width: 40, height: 5)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())

                HStack(spacing: 8) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .accessibilityHidden(true)
                    Text(isExpanded ? "Hide Starters" : "Browse Starters")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isExpanded ? "Hide Starters" : "Browse Starters")
        .simultaneousGesture(drawerDrag)
    }

    private var drawerDrag: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                if value.translation.height < -40 {
                    withAnimation { isExpanded = true }
                } else if value.translation.height > 40 {
                    withAnimation { isExpanded = false }
                }
            }
    }

    private var templateStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(templates, id: \.id) { template in
                    starterCard(template)
                }
                createSplitCard
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func starterCard(_ template: WorkoutTemplate) -> some View {
        Button {
            onSelect(template)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(template.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading)
                Text("\(template.orderedExercises.count) lifts")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Text("Use as starting point")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(GymTheme.accent)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(minWidth: cardMinWidth, maxWidth: cardMaxWidth, minHeight: 44, alignment: .leading)
            .background(GymTheme.cardElevated, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(template.name), \(template.orderedExercises.count) lifts, Use as starting point")
    }

    private var createSplitCard: some View {
        Button {
            onCreateSplit()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(GymTheme.accent)
                    .accessibilityHidden(true)
                Text("Create Your Own Split")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Text("Build a personal routine")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(minWidth: cardMinWidth, maxWidth: cardMaxWidth, minHeight: 44, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(GymTheme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6]))
            )
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Create Your Own Split, Build a personal routine")
    }
}

#Preview {
    StarterTemplatesDrawer(templates: [], isExpanded: .constant(true), onSelect: { _ in }, onCreateSplit: {})
        .preferredColorScheme(.dark)
}
