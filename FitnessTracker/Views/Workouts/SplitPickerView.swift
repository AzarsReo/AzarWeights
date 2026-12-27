import SwiftUI
import SwiftData

/// Pick (or change) the active workout split.
struct SplitPickerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutSplit.name) private var queriedSplits: [WorkoutSplit]
    private var splits: [WorkoutSplit] { queriedSplits.filter { AccountScope.shows($0.ownerUID) } }

    @State private var selected: WorkoutSplit?
    @State private var weekdayAssignments: [UUID: Int] = [:]
    @State private var showingSplitBuilder = false
    @State private var saveError: String?

    private let weekdaySymbols = Calendar.current.veryShortWeekdaySymbols
    private let weekdayNames = Calendar.current.weekdaySymbols

    var body: some View {
        // ScrollView (not List) so expanded day chips never nest lazy layouts that steal vertical drag.
        ScrollView(.vertical, showsIndicators: true) {
            LazyVStack(alignment: .leading, spacing: 12, pinnedViews: []) {
                ForEach(splits, id: \.id) { split in
                    splitCard(split)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .padding(.bottom, 28)
        }
        .scrollDisabled(false)
        .scrollIndicators(.visible, axes: .vertical)
        .scrollBounceBehavior(.automatic)
        .background(GymTheme.background.ignoresSafeArea())
        .navigationTitle("Workout Split")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingSplitBuilder = true
                } label: {
                    Label("New Split", systemImage: "plus")
                }
                .accessibilityLabel("New Split")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    guard applySelection() else { return }
                    dismiss()
                }
                .disabled(selected == nil && activeSplit == nil)
                .fontWeight(.semibold)
                .accessibilityLabel("Save")
            }
        }
        .sheet(isPresented: $showingSplitBuilder) {
            SplitBuilderView()
                .gymScrollingSheet()
        }
        .saveFailureAlert($saveError)
        .onAppear {
            selected = splits.first(where: \.isActive)
            if let selected {
                seedDefaults(for: selected, preferExisting: true)
            }
        }
    }

    private var activeSplit: WorkoutSplit? { splits.first(where: \.isActive) }

    private func isExpanded(_ split: WorkoutSplit) -> Bool {
        selected?.id == split.id || (selected == nil && split.isActive)
    }

    @ViewBuilder
    private func splitCard(_ split: WorkoutSplit) -> some View {
        let expanded = isExpanded(split)
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation {
                    selected = split
                    seedDefaults(for: split)
                }
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(split.name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(split.splitDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(split.daysPerWeek) days / week")
                            .font(.caption)
                            .foregroundStyle(GymTheme.accent)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if split.isActive || selected?.id == split.id {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(GymTheme.accent)
                            .accessibilityHidden(true)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(split.name), \(split.splitDescription), \(split.daysPerWeek) days / week")
            .accessibilityAddTraits((split.isActive || selected?.id == split.id) ? .isSelected : AccessibilityTraits())

            if expanded {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(split.orderedTemplates, id: \.id) { template in
                        templateWeekdayBlock(template)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
                .onAppear {
                    for template in split.orderedTemplates {
                        if weekdayAssignments[template.id] == nil,
                           let existing = template.assignedWeekdays.first {
                            weekdayAssignments[template.id] = existing
                        }
                    }
                }
            }
        }
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 14))
    }

    private func templateWeekdayBlock(_ template: WorkoutTemplate) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(template.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            // Non-lazy Grid — LazyVGrid inside scroll views was swallowing vertical drags.
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    dayChip("—", accessibilityLabel: "No weekday", selected: weekdayAssignments[template.id] == nil) {
                        weekdayAssignments[template.id] = nil
                    }
                    ForEach(1...3, id: \.self) { day in
                        dayChip(
                            weekdaySymbols[day - 1],
                            accessibilityLabel: weekdayNames[day - 1],
                            selected: weekdayAssignments[template.id] == day
                        ) {
                            assign(day, to: template.id)
                        }
                    }
                }
                GridRow {
                    ForEach(4...7, id: \.self) { day in
                        dayChip(
                            weekdaySymbols[day - 1],
                            accessibilityLabel: weekdayNames[day - 1],
                            selected: weekdayAssignments[template.id] == day
                        ) {
                            assign(day, to: template.id)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(GymTheme.cardElevated, in: RoundedRectangle(cornerRadius: 10))
    }

    private func assign(_ day: Int, to templateID: UUID) {
        for key in weekdayAssignments.keys where weekdayAssignments[key] == day {
            weekdayAssignments[key] = nil
        }
        weekdayAssignments[templateID] = day
    }

    private func dayChip(_ title: String, accessibilityLabel: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? GymTheme.accent : GymTheme.card, in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(selected ? .black : .primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(selected ? .isSelected : AccessibilityTraits())
    }

    private func seedDefaults(for split: WorkoutSplit, preferExisting: Bool = false) {
        let preferred = [2, 3, 4, 5, 6, 7, 1]
        for (index, template) in split.orderedTemplates.enumerated() {
            if preferExisting, let existing = template.assignedWeekdays.first {
                weekdayAssignments[template.id] = existing
            } else if weekdayAssignments[template.id] == nil, index < preferred.count {
                weekdayAssignments[template.id] = preferred[index]
            }
        }
    }

    @discardableResult
    private func applySelection() -> Bool {
        let target = selected ?? activeSplit
        guard let target else { return false }
        for split in splits {
            split.isActive = (split.id == target.id)
        }
        for template in target.templates {
            if let day = weekdayAssignments[template.id] {
                template.assignedWeekdays = [day]
            } else {
                template.assignedWeekdays = []
            }
        }
        guard ModelSave.persist(modelContext) else {
            saveError = ModelSave.failureMessage
            return false
        }
        return true
    }
}

#Preview {
    NavigationStack {
        SplitPickerView()
    }
    .preferredColorScheme(.dark)
}
