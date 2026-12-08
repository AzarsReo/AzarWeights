import SwiftUI
import SwiftData

/// Month calendar of session check-ins.
struct CalendarView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSession.checkedInAt, order: .reverse)
    private var sessions: [WorkoutSession]
    @Query(filter: #Predicate<WorkoutTemplate> { $0.isCustom == true }, sort: \WorkoutTemplate.name)
    private var customTemplates: [WorkoutTemplate]
    @Query(filter: #Predicate<WorkoutSplit> { $0.isActive == true })
    private var activeSplits: [WorkoutSplit]
    @Query(sort: \ProgressPhoto.capturedOn, order: .reverse)
    private var progressPhotos: [ProgressPhoto]

    @State private var visibleMonth: Date = .now
    @State private var selectedDay: Date?
    @State private var showingDayDetail = false
    @State private var fullScreenDay: Date?
    @State private var openFullScreenAfterSheet = false

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 7)
    private let dayModuleHeight: CGFloat = 48

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    monthHeader
                    weekdayHeader
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(daysInMonth, id: \.self) { day in
                            if let day {
                                dayCell(day)
                            } else {
                                Color.clear.frame(maxWidth: .infinity, minHeight: dayModuleHeight)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity)
            }
            .gymVerticalScroll()
            .background(GymTheme.background.ignoresSafeArea())
            .navigationTitle("Calendar")
            .sheet(isPresented: $showingDayDetail, onDismiss: {
                guard openFullScreenAfterSheet, let selectedDay else { return }
                openFullScreenAfterSheet = false
                fullScreenDay = selectedDay
            }) {
                if let selectedDay {
                    NavigationStack {
                        dayDetail(for: selectedDay, isFullScreen: false)
                    }
                    .presentationDetents([.medium, .large])
                    .gymScrollingSheet()
                }
            }
            .fullScreenCover(isPresented: fullScreenPresented) {
                if let fullScreenDay {
                    NavigationStack {
                        dayDetail(for: fullScreenDay, isFullScreen: true)
                    }
                    .background(GymTheme.background.ignoresSafeArea())
                }
            }
        }
    }

    private func dayDetail(for date: Date, isFullScreen: Bool) -> some View {
        DayDetailView(
            date: date,
            customTemplates: customTemplates,
            splitTemplates: activeSplits.first?.orderedTemplates ?? [],
            isFullScreen: isFullScreen,
            onRequestFullScreen: {
                openFullScreenAfterSheet = true
                showingDayDetail = false
            }
        )
    }

    private var fullScreenPresented: Binding<Bool> {
        Binding(
            get: { fullScreenDay != nil },
            set: { if !$0 { fullScreenDay = nil } }
        )
    }

    private var monthHeader: some View {
        HStack {
            Button {
                visibleMonth = calendar.date(byAdding: .month, value: -1, to: visibleMonth) ?? visibleMonth
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
            }
            Spacer()
            Text(visibleMonth, format: .dateTime.month(.wide).year())
                .font(.title3.bold())
            Spacer()
            Button {
                visibleMonth = calendar.date(byAdding: .month, value: 1, to: visibleMonth) ?? visibleMonth
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 44, height: 44)
            }
        }
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Array(calendar.veryShortWeekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var daysInMonth: [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: visibleMonth),
              let firstWeekday = calendar.dateComponents([.weekday], from: monthInterval.start).weekday
        else { return [] }

        var days: [Date?] = Array(repeating: nil, count: firstWeekday - 1)
        var day = monthInterval.start
        while day < monthInterval.end {
            days.append(day)
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? monthInterval.end
        }
        return days
    }

    private func dayCell(_ day: Date) -> some View {
        let sessions = sessionsOn(day)
        let hasPhoto = hasProgressPhoto(on: day)
        let isToday = calendar.isDateInToday(day)
        return Button {
            selectedDay = day
            showingDayDetail = true
        } label: {
            VStack(spacing: 8) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.subheadline.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? GymTheme.accent : .primary)
                HStack(spacing: 8) {
                    if hasPhoto {
                        Image(systemName: "camera.fill")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 8, height: 8)
                            .foregroundStyle(GymTheme.accent)
                            .accessibilityHidden(true)
                    }
                    ForEach(sessions.prefix(3), id: \.id) { session in
                        Circle()
                            .fill(GymTheme.sessionMarker(session.status))
                            .frame(width: 8, height: 8)
                    }
                }
                .frame(height: 8)
            }
            .frame(maxWidth: .infinity, minHeight: dayModuleHeight)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(sessions.isEmpty && !hasPhoto ? Color.clear : GymTheme.card)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayAccessibilityLabel(day, sessions: sessions, hasPhoto: hasPhoto))
    }

    private func sessionsOn(_ day: Date) -> [WorkoutSession] {
        sessions.filter { calendar.isDate($0.checkedInAt, inSameDayAs: day) }
    }

    private func hasProgressPhoto(on day: Date) -> Bool {
        progressPhotos.contains { calendar.isDate($0.capturedOn, inSameDayAs: day) }
    }

    private func dayAccessibilityLabel(_ day: Date, sessions: [WorkoutSession], hasPhoto: Bool) -> String {
        var parts = [day.formatted(date: .abbreviated, time: .omitted)]
        if sessions.isEmpty {
            parts.append("No workout")
        } else {
            parts.append(sessions.count == 1 ? "1 workout" : "\(sessions.count) workouts")
        }
        if hasPhoto {
            parts.append("Progress photo")
        }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    CalendarView()
        .preferredColorScheme(.dark)
}
