import SwiftUI

/// Calendar heatmap of training days (temporal → daily patterns).
/// Intensity encodes workout count; labels + accessibility carry the meaning (not color alone).
struct TrainingCalendarHeatmap: View {
    struct DayCell: Identifiable, Hashable {
        var id: Date { date }
        let date: Date
        let workoutCount: Int
        let volume: Double
    }

    var days: [DayCell] = []
    var unitAbbreviation: String = "lbs"

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var maxCount: Int {
        max(days.map(\.workoutCount).max() ?? 0, 1)
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...]) + Array(symbols[..<first])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Training Rhythm")
                .font(.title3.bold())
            Text("Last \(days.isEmpty ? 84 : days.count) days — darker cells mean more sessions that day.")
                .font(.caption)
                .foregroundStyle(.secondary)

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
                        .frame(height: 14)
                        .overlay {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(GymChartPalette.grid, lineWidth: 0.5)
                        }
                        .accessibilityLabel(accessibilityLabel(for: cell))
                }
            }

            HStack(spacing: 8) {
                Text("Fewer")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                ForEach(0..<5, id: \.self) { step in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(GymChartPalette.volumeFill(intensity: Double(step) / 4.0))
                        .frame(width: 14, height: 10)
                }
                Text("More")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summaryLabel)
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
        if cell.workoutCount == 0 { return GymTheme.cardElevated }
        return GymChartPalette.volumeFill(intensity: Double(cell.workoutCount) / Double(maxCount))
    }

    private func accessibilityLabel(for cell: DayCell) -> String {
        guard cell.workoutCount >= 0 else { return "Padding" }
        let day = cell.date.formatted(date: .abbreviated, time: .omitted)
        if cell.workoutCount == 0 { return "\(day): rest" }
        let vol = String(format: "%.0f %@", cell.volume, unitAbbreviation)
        return "\(day): \(cell.workoutCount) workout\(cell.workoutCount == 1 ? "" : "s"), \(vol) volume"
    }

    private var summaryLabel: String {
        let trained = days.filter { $0.workoutCount > 0 }.count
        return "Training rhythm calendar. \(trained) days with workouts in the recent window."
    }
}

#Preview {
    let cal = Calendar.current
    let start = cal.startOfDay(for: .now)
    let sample: [TrainingCalendarHeatmap.DayCell] = (0..<84).compactMap { offset in
        guard let date = cal.date(byAdding: .day, value: offset - 83, to: start) else { return nil }
        let count = [0, 0, 1, 0, 2, 1, 0][offset % 7]
        return .init(date: date, workoutCount: count, volume: Double(count) * 8000)
    }
    return TrainingCalendarHeatmap(days: sample)
        .padding()
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}
