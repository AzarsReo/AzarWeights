import SwiftUI
import SwiftData

/// Stable identity for a calendar day so sheets present with content on the first tap.
private struct CalendarDayItem: Identifiable, Hashable {
    let date: Date

    var id: Date { date }
}

/// Month calendar of session check-ins.
struct CalendarView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(sort: \WorkoutSession.checkedInAt, order: .reverse)
    private var queriedSessions: [WorkoutSession]
    @Query(filter: #Predicate<WorkoutTemplate> { $0.isCustom == true }, sort: \WorkoutTemplate.name)
    private var queriedCustomTemplates: [WorkoutTemplate]
    @Query(filter: #Predicate<WorkoutSplit> { $0.isActive == true })
    private var queriedActiveSplits: [WorkoutSplit]
    @Query(sort: \ProgressPhoto.capturedOn, order: .reverse)
    private var queriedProgressPhotos: [ProgressPhoto]
    private var sessions: [WorkoutSession] { queriedSessions.filter { AccountScope.shows($0.ownerUID) } }
    private var customTemplates: [WorkoutTemplate] { queriedCustomTemplates.filter { AccountScope.shows($0.ownerUID) } }
    private var activeSplits: [WorkoutSplit] { queriedActiveSplits.filter { AccountScope.shows($0.ownerUID) } }
    private var progressPhotos: [ProgressPhoto] { queriedProgressPhotos.filter { AccountScope.shows($0.ownerUID) } }

    @State private var visibleMonth: Date = .now
    /// Drives the day sheet. `sheet(item:)` guarantees content exists on first presentation —
    /// `sheet(isPresented:)` + `if let selectedDay` often opened an empty sheet on the first tap.
    @State private var sheetDay: CalendarDayItem?
    @State private var fullScreenDay: CalendarDayItem?
    @State private var pendingFullScreenDay: CalendarDayItem?

    private let calendar = Calendar.current

    /// Tighter gutters on the phone so each day stays closer to a 44pt target.
    private var gridSpacing: CGFloat { horizontalSizeClass == .regular ? 8 : 4 }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: 7)
    }

    /// Floor only. Dynamic Type can grow the row past this.
    private var dayCellMinHeight: CGFloat { horizontalSizeClass == .regular ? 72 : 48 }

    var body: some View {
        NavigationStack {
            ScrollView {
                GymPage(maxWidth: GymLayout.calendarMaxWidth) {
                    VStack(spacing: 16) {
                        monthHeader
                        weekdayHeader
                        LazyVGrid(columns: columns, spacing: gridSpacing) {
                            ForEach(daysInMonth, id: \.self) { day in
                                if let day {
                                    dayCell(day)
                                } else {
                                    Color.clear
                                        .frame(maxWidth: .infinity, minHeight: dayCellMinHeight)
                                }
                            }
                        }
                        activityLegend
                    }
                }
            }
            .gymVerticalScroll()
            .background(GymTheme.background.ignoresSafeArea())
            .navigationTitle("Calendar")
            .sheet(item: $sheetDay, onDismiss: {
                guard let pendingFullScreenDay else { return }
                self.pendingFullScreenDay = nil
                fullScreenDay = pendingFullScreenDay
            }) { day in
                NavigationStack {
                    dayDetail(for: day.date, isFullScreen: false) {
                        pendingFullScreenDay = day
                        sheetDay = nil
                    }
                }
                .presentationDetents([.medium, .large])
                .gymScrollingSheet()
            }
            .fullScreenCover(item: $fullScreenDay) { day in
                NavigationStack {
                    dayDetail(for: day.date, isFullScreen: true) {}
                }
                .background(GymTheme.background.ignoresSafeArea())
            }
        }
    }

    private func dayDetail(
        for date: Date,
        isFullScreen: Bool,
        onRequestFullScreen: @escaping () -> Void
    ) -> some View {
        DayDetailView(
            date: date,
            customTemplates: customTemplates,
            splitTemplates: activeSplits.first?.orderedTemplates ?? [],
            isFullScreen: isFullScreen,
            onRequestFullScreen: onRequestFullScreen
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
        let dayStart = calendar.startOfDay(for: day)
        let sessions = sessionsOn(dayStart)
        let hasPhoto = hasProgressPhoto(on: dayStart)
        let isToday = calendar.isDateInToday(dayStart)
        return Button {
            // One state write presents the sheet with that day's content immediately.
            sheetDay = CalendarDayItem(date: dayStart)
        } label: {
            VStack(spacing: 8) {
                Text("\(calendar.component(.day, from: dayStart))")
                    .font(.subheadline.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? GymTheme.accent : .primary)
                HStack(spacing: 8) {
                    if hasPhoto {
                        Image(systemName: mediaSymbol(on: dayStart))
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
            .frame(maxWidth: .infinity, minHeight: dayCellMinHeight)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(sessions.isEmpty && !hasPhoto ? Color.clear : GymTheme.card)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayAccessibilityLabel(dayStart, sessions: sessions, hasPhoto: hasPhoto))
    }

    private var activityLegend: some View {
        HStack(spacing: 16) {
            legendMark(GymTheme.accent, "Done")
            legendMark(GymTheme.info, "In progress")
            HStack(spacing: 4) {
                Image(systemName: "camera.fill")
                    .font(.caption2)
                    .foregroundStyle(GymTheme.accent)
                    .accessibilityHidden(true)
                Text("Photo")
            }
            HStack(spacing: 4) {
                Image(systemName: "video.fill")
                    .font(.caption2)
                    .foregroundStyle(GymTheme.accent)
                    .accessibilityHidden(true)
                Text("Video")
            }
            Spacer(minLength: 0)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }

    private func legendMark(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(title)
        }
    }

    private func sessionsOn(_ day: Date) -> [WorkoutSession] {
        sessions.filter { calendar.isDate($0.checkedInAt, inSameDayAs: day) }
    }

    private func hasProgressPhoto(on day: Date) -> Bool {
        progressPhotos.contains { calendar.isDate($0.capturedOn, inSameDayAs: day) }
    }

    private func mediaOn(_ day: Date) -> [ProgressPhoto] {
        progressPhotos.filter { calendar.isDate($0.capturedOn, inSameDayAs: day) }
    }

    private func mediaSymbol(on day: Date) -> String {
        let items = mediaOn(day)
        let hasVideo = items.contains(where: \.isVideo)
        let hasStill = items.contains { !$0.isVideo }
        if hasVideo && hasStill { return "photo.on.rectangle.angled" }
        if hasVideo { return "video.fill" }
        return "camera.fill"
    }

    private func mediaAccessibilityLabel(on day: Date) -> String {
        let items = mediaOn(day)
        let hasVideo = items.contains(where: \.isVideo)
        let hasStill = items.contains { !$0.isVideo }
        if hasVideo && hasStill { return "Progress photo and video" }
        if hasVideo { return "Progress video" }
        return "Progress photo"
    }

    private func dayAccessibilityLabel(_ day: Date, sessions: [WorkoutSession], hasPhoto: Bool) -> String {
        var parts = [day.formatted(date: .abbreviated, time: .omitted)]
        if sessions.isEmpty {
            parts.append("No workout")
        } else {
            parts.append(sessions.count == 1 ? "1 workout" : "\(sessions.count) workouts")
        }
        if hasPhoto {
            parts.append(mediaAccessibilityLabel(on: calendar.startOfDay(for: day)))
        }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    CalendarView()
        .preferredColorScheme(.dark)
}
