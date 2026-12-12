import SwiftUI
import SwiftData
import UIKit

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
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedTab: AppTab = .home

    /// Phone keeps swipe paging. iPad uses the system tab bar — paging fights the pointer and the back swipe.
    private var usesSystemTabs: Bool {
        reduceMotion || horizontalSizeClass == .regular
    }

    init() {
        SystemTabBarChrome.apply()
    }

    var body: some View {
        Group {
            if usesSystemTabs {
                // System tabs: Reduce Motion, and regular width (iPad).
                TabView(selection: $selectedTab) {
                    tabRoots
                }
                .toolbarBackground(Color.black, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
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
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    GymTabBar(selection: $selectedTab)
                }
            }
        }
        // Keep the page switcher on the screen bottom. Logging a set brings up
        // the keyboard over the bar; the bar itself does not travel with it.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .tint(Color.brandAccent)
        .accessibilityHint(usesSystemTabs ? "" : "Swipe left or right to move between Home, Workouts, Calendar, and Progress.")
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
                            .font(.body.weight(.semibold))
                        Text(tab.title)
                            .font(.caption.weight(selection == tab ? .semibold : .regular))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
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
        .background {
            Color.black
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color.white.opacity(0.28))
                        .frame(height: 2)
                }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main tabs")
    }
}

/// Opaque black tab bar with a hairline, including the system bar used when Reduce Motion is on.
private enum SystemTabBarChrome {
    static func apply() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .black
        appearance.shadowColor = UIColor(white: 1, alpha: 0.28)
        let tabBar = UITabBar.appearance()
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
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
