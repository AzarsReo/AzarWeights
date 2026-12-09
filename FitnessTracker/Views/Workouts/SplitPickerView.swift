import SwiftUI
import SwiftData

/// Pick (or change) the active workout split.
struct SplitPickerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkoutSplit.name) private var splits: [WorkoutSplit]

    @State private var selected: WorkoutSplit?
    @State private var weekdayAssignments: [UUID: Int] = [:]
    @State private var showingSplitBuilder = false
    @State private var saveError: String?

    private let weekdaySymbols = Calendar.current.veryShortWeekdaySymbols
    private let weekdayNames = Calendar.current.weekdaySymbols

    var body: some View {
        List {
            ForEach(splits, id: \.id) { split in
                Section {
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
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("\(split.name), \(split.splitDescription), \(split.daysPerWeek) days / week")
                    .accessibilityAddTraits((split.isActive || selected?.id == split.id) ? .isSelected : AccessibilityTraits())
                    .listRowBackground(GymTheme.card)

                    if selected?.id == split.id || (selected == nil && split.isActive) {
                        ForEach(split.orderedTemplates, id: \.id) { template in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(template.name)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                // Grid instead of a nested horizontal ScrollView so the split list can scroll vertically.
                                LazyVGrid(
                                    columns: [
                                        GridItem(.flexible(), spacing: 8),
                                        GridItem(.flexible(), spacing: 8),
                                        GridItem(.flexible(), spacing: 8),
                                        GridItem(.flexible(), spacing: 8)
                                    ],
                                    spacing: 8
                                ) {
                                    dayChip("—", accessibilityLabel: "No weekday", selected: weekdayAssignments[template.id] == nil) {
                                        weekdayAssignments[template.id] = nil
                                    }
                                    ForEach(1...7, id: \.self) { day in
                                        dayChip(
                                            weekdaySymbols[day - 1],
                                            accessibilityLabel: weekdayNames[day - 1],
                                            selected: weekdayAssignments[template.id] == day
                                        ) {
                                            for key in weekdayAssignments.keys where weekdayAssignments[key] == day {
                                                weekdayAssignments[key] = nil
                                            }
                                            weekdayAssignments[template.id] = day
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .listRowBackground(GymTheme.cardElevated)
                            .onAppear {
                                if weekdayAssignments[template.id] == nil,
                                   let existing = template.assignedWeekdays.first {
                                    weekdayAssignments[template.id] = existing
                                }
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .gymVerticalScroll()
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

    private func dayChip(_ title: String, accessibilityLabel: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(minWidth: 44, minHeight: 44)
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
