import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var store: SteadyStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: Tab = .today

    enum Tab: Hashable {
        case today
        case trends
        case settings
    }

    var body: some View {
        let palette = SteadyPalette(colorScheme: colorScheme)

        TabView(selection: $selectedTab) {
            TodayView()
                .tabItem {
                    Label("Today", systemImage: "bolt.circle.fill")
                }
                .tag(Tab.today)

            TrendsView()
                .tabItem {
                    Label("Trends", systemImage: "chart.line.uptrend.xyaxis")
                }
                .tag(Tab.trends)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(Tab.settings)
        }
        .tint(store.accentTheme.primary)
        .background(palette.appBackground.ignoresSafeArea())
    }
}

// MARK: - Shared Card & Section Styling Helpers

struct SteadyCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    var borderColor: Color? = nil
    var padding: CGFloat = 16
    @ViewBuilder let content: () -> Content

    var body: some View {
        let palette = SteadyPalette(colorScheme: colorScheme)
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(palette.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(borderColor ?? palette.borderSubtle, lineWidth: 1)
            )
            .shadow(color: palette.cardShadow, radius: palette.isDark ? 12 : 8, x: 0, y: 4)
    }
}

struct SteadyCardHeader: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    var badge: String? = nil

    var body: some View {
        let palette = SteadyPalette(colorScheme: colorScheme)
        HStack(alignment: .center) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.textSecondary)
            Spacer()
            if let badge {
                Text(badge)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.pillBackground))
            }
        }
    }
}

#if DEBUG
#Preview {
    MainTabView()
        .environmentObject(SteadyStore())
        .preferredColorScheme(.dark)
}
#endif
