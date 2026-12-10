import SwiftUI
import SwiftData

enum AppTab: Int, CaseIterable, Hashable, Identifiable {
    case home
    case workouts
    case calendar
    case progress

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .workouts: return "Workouts"
        case .calendar: return "Calendar"
        case .progress: return "Progress"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house.fill"
        case .workouts: return "dumbbell.fill"
        case .calendar: return "calendar"
        case .progress: return "chart.line.uptrend.xyaxis"
        }
    }
}

/// Root 4-tab shell. Swipe horizontally between pages; tab bar stays as the non-gesture alternative.
struct MainTabView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedTab: AppTab = .home

    var body: some View {
        Group {
            if reduceMotion {
                // System tabs only — no page slide when Reduce Motion is on.
                TabView(selection: $selectedTab) {
                    tabRoots
                }
            } else {
                TabView(selection: $selectedTab) {
                    HomeView()
                        .tag(AppTab.home)
                    WorkoutsView()
                        .tag(AppTab.workouts)
                    CalendarView()
                        .tag(AppTab.calendar)
                    ProgressOverviewView()
                        .tag(AppTab.progress)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(GymMotion.travel, value: selectedTab)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    GymTabBar(selection: $selectedTab)
                }
            }
        }
        .tint(Color.brandAccent)
        .accessibilityHint(reduceMotion ? "" : "Swipe left or right to move between Home, Workouts, Calendar, and Progress.")
    }

    @ViewBuilder
    private var tabRoots: some View {
        HomeView()
            .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.systemImage) }
            .tag(AppTab.home)

        WorkoutsView()
            .tabItem { Label(AppTab.workouts.title, systemImage: AppTab.workouts.systemImage) }
            .tag(AppTab.workouts)

        CalendarView()
            .tabItem { Label(AppTab.calendar.title, systemImage: AppTab.calendar.systemImage) }
            .tag(AppTab.calendar)

        ProgressOverviewView()
            .tabItem { Label(AppTab.progress.title, systemImage: AppTab.progress.systemImage) }
            .tag(AppTab.progress)
    }
}

/// Bottom destinations with icon + label; mirrors system tab bar, keeps swipe discoverable.
private struct GymTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    withAnimation(GymMotion.travel) {
                        selection = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 18, weight: .semibold))
                        Text(tab.title)
                            .font(.caption2.weight(selection == tab ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(selection == tab ? GymTheme.accent : Color.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(
            GymTheme.card
                .shadow(color: .black.opacity(0.25), radius: 8, y: -2)
                .ignoresSafeArea(edges: .bottom)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main tabs")
    }
}

#Preview {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: Schema(FitnessTrackerSchema.allTypes),
        configurations: configuration
    )
    return MainTabView()
        .modelContainer(container)
}
