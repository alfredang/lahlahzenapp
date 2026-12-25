import SwiftUI

/// Root bottom-tab navigation: the practice screen, Settings, Feedback and About.
struct MainTabView: View {
    @StateObject private var settings = PracticeSettings()

    private var lang: AppLanguage { settings.language }

    var body: some View {
        TabView {
            PracticeView()
                .tabItem { Label(lang.t("Practice", "练习"), systemImage: "leaf.fill") }

            SettingsView()
                .tabItem { Label(lang.t("Settings", "设置"), systemImage: "slider.horizontal.3") }

            FeedbackView(lang: lang)
                .tabItem { Label(lang.t("Feedback", "反馈"), systemImage: "bubble.left.and.bubble.right.fill") }

            AboutView(lang: lang)
                .tabItem { Label(lang.t("About", "关于"), systemImage: "info.circle.fill") }
        }
        .environmentObject(settings)
        .environment(\.locale, lang.locale)
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
    }
}

#Preview {
    MainTabView()
}
