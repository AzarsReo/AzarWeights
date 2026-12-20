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

/// Floating capsule destinations — soft material instead of a hard hairline shelf.
private struct GymTabBar: View {
    @Binding var selection: AppTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                tabButton(tab)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.22),
                                    Color.brandAccent.opacity(0.18),
                                    Color.white.opacity(0.06)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                }
                .shadow(color: Color.brandAccent.opacity(0.18), radius: 16, y: 4)
                .shadow(color: Color.black.opacity(0.45), radius: 12, y: 6)
        }
        // Soft fade into content above the bar — no hard divider line.
        .background(alignment: .top) {
            LinearGradient(
                colors: [
                    Color.clear,
                    Color.black.opacity(0.55)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 28)
            .offset(y: -22)
            .allowsHitTesting(false)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main tabs")
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let isSelected = selection == tab
        return Button {
            withAnimation(reduceMotion ? GymMotion.reduced : GymMotion.travel) {
                selection = tab
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.systemImage)
                    .font(.body.weight(.semibold))
                    .symbolEffect(.bounce, value: isSelected && !reduceMotion)
                Text(tab.title)
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(isSelected ? Color.white : Color.secondary)
            .background {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.brandAccent.opacity(0.95),
                                    Color.brandAccent.opacity(0.72)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .matchedGeometryEffect(id: "selectedTab", in: tabNamespace)
                        .shadow(color: Color.brandAccent.opacity(0.45), radius: 8, y: 2)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

/// Soft system tab chrome for Reduce Motion / iPad — no bright hairline shelf.
private enum SystemTabBarChrome {
    static func apply() {
        let appearance = UITabBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        appearance.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        appearance.shadowColor = .clear
        let tabBar = UITabBar.appearance()
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.isTranslucent = true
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
