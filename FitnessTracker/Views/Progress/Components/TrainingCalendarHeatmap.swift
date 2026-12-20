import SwiftUI

/// Calendar heatmap of training days (temporal → daily patterns).
/// Binary: rest vs trained. Extra sessions on the same day do not change the fill.
struct TrainingCalendarHeatmap: View {
    struct DayCell: Identifiable, Hashable {
        var id: Date { date }
        let date: Date
        let workoutCount: Int
        let volume: Double

        var didTrain: Bool { workoutCount > 0 }
    }

    var days: [DayCell] = []
    var takeaway: String? = nil

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...]) + Array(symbols[..<first])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Are you working out consistently?")
                .font(.title3.bold())
            Text("\(monthCaption). Filled cells are days you trained. Empty cells are rest days.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 4) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(paddedDays) { cell in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(fill(for: cell))
                        .frame(height: 16)
                        .overlay {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(GymChartPalette.grid, lineWidth: 0.5)
                        }
                        .accessibilityLabel(accessibilityLabel(for: cell))
                }
            }

            HStack(spacing: 12) {
                legendSwatch(fill: GymTheme.cardElevated, label: "Rest")
                legendSwatch(fill: GymChartPalette.primary, label: "Trained")
                Spacer(minLength: 0)
            }
            .accessibilityHidden(true)

            Text(takeaway ?? defaultTakeaway)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summaryLabel)
    }

    private var monthCaption: String {
        guard let first = days.first else { return "This month" }
        return first.date.formatted(.dateTime.month(.wide).year())
    }

    private var defaultTakeaway: String {
        let trained = days.filter { $0.workoutCount > 0 }.count
        let dayWord = trained == 1 ? "day" : "days"
        return "\(trained) \(dayWord) trained this month."
    }

    /// Leading blanks so the first day aligns to the calendar weekday column.
    private var paddedDays: [DayCell] {
        guard let first = days.first else { return [] }
        let weekday = calendar.component(.weekday, from: first.date)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        let blanks: [DayCell] = (0..<leading).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -(leading - offset), to: first.date) else {
                return nil
            }
            return DayCell(date: date, workoutCount: -1, volume: 0)
        }
        return blanks + days
    }

    private func fill(for cell: DayCell) -> Color {
        if cell.workoutCount < 0 { return .clear }
        if cell.didTrain { return GymChartPalette.primary }
        return GymTheme.cardElevated
    }

    private func legendSwatch(fill: Color, label: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(fill)
                .frame(width: 14, height: 10)
                .overlay {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(GymChartPalette.grid, lineWidth: 0.5)
                }
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func accessibilityLabel(for cell: DayCell) -> String {
        guard cell.workoutCount >= 0 else { return "Padding" }
        let day = cell.date.formatted(date: .abbreviated, time: .omitted)
        return cell.didTrain ? "\(day): trained" : "\(day): rest"
    }

    private var summaryLabel: String {
        let trained = days.filter { $0.workoutCount > 0 }.count
        return "Training consistency for \(monthCaption). \(trained) days trained. \(takeaway ?? defaultTakeaway)"
    }
}

#Preview("Training consistency") {
    let cal = Calendar.current
    let start = cal.startOfDay(for: .now)
    let sample: [TrainingCalendarHeatmap.DayCell] = (0..<28).compactMap { offset in
        guard let date = cal.date(byAdding: .day, value: offset - 27, to: start) else { return nil }
        let count = [0, 0, 1, 0, 2, 1, 0][offset % 7]
        return .init(date: date, workoutCount: count, volume: Double(count) * 8000)
    }
    return TrainingCalendarHeatmap(
        days: sample,
        takeaway: "12 days trained this month. 4 workouts this week vs 5 workouts last week."
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding()
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}
