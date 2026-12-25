import SwiftUI

/// About tab — app summary, developer (Tertiary Infotech Academy) with a website
/// link, the privacy and terms pages, and the build version. Styled to match the app's zen palette.
struct AboutView: View {
    var lang: AppLanguage = .en

    private let developerURL = URL(string: "https://www.tertiaryinfotech.com")!
    private let privacyURL = URL(string: "https://www.tertiaryinfotech.com/privacy")!
    private let termsURL = URL(string: "https://www.tertiaryinfotech.com/terms")!

    private var versionString: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(lang.t("About", "关于"))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.ink)

                    card {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("LahLah Zen")
                                .font(.system(.title3, design: .rounded).weight(.bold))
                                .foregroundStyle(Theme.ink)
                            Text(lang.t(
                                "A quiet space for breath meditation. Follow a soothing voice, or sit in silence from 10 up to 60 minutes and let a soft bell close your practice. Choose your length, a calming animated background, and soft background music — our own soundtracks or your own songs.",
                                "一处安静的呼吸冥想空间。你可以跟随舒缓的引导，也可以静默冥想，从 10 分钟逐步延长到 60 分钟，由柔和的钟声结束练习。你还可以选择练习时长、宁静的动态背景和轻柔的背景音乐——使用内置配乐或你自己的歌曲。"))
                                .font(.callout)
                                .foregroundStyle(Theme.mutedInk)
                        }
                    }

                    section(lang.t("Developer", "开发者")) {
                        card {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: 12) {
                                    Image(systemName: "building.2.fill")
                                        .foregroundStyle(Theme.accent)
                                        .frame(width: 26)
                                    Text("Tertiary Infotech Academy Pte Ltd")
                                        .font(.system(.body, design: .rounded))
                                        .foregroundStyle(Theme.ink)
                                }
                                .padding(.vertical, 14)

                                Divider().overlay(Color.white.opacity(0.12))

                                linkRow("globe", "tertiaryinfotech.com", developerURL)
                                Divider().overlay(Color.white.opacity(0.12))
                                linkRow("lock.fill", lang.t("Privacy Policy", "隐私政策"), privacyURL)
                                Divider().overlay(Color.white.opacity(0.12))
                                linkRow("doc.text.fill", lang.t("Terms of Use", "使用条款"), termsURL)
                            }
                        }
                    }

                    section(lang.t("About", "关于")) {
                        card {
                            Text(lang.t(
                                "Narration is generated on-device with neural text-to-speech and warmed for calm. No login, no accounts, no data collection — everything plays locally on your iPhone.",
                                "旁白由神经网络语音合成技术生成，并经过柔和处理。无需登录，无需账号，不收集任何数据——一切都在你的 iPhone 上本地播放。"))
                                .font(.callout)
                                .foregroundStyle(Theme.mutedInk)
                                .padding(.vertical, 2)
                        }
                    }

                    card {
                        HStack {
                            Text(lang.t("Version", "版本"))
                                .font(.system(.body, design: .rounded))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Text(versionString)
                                .font(.system(.body, design: .rounded))
                                .foregroundStyle(Theme.mutedInk)
                        }
                    }
                }
                .padding(22)
            }
        }
    }

    private func linkRow(_ icon: String, _ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 26)
                Text(title)
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(Theme.accent)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .foregroundStyle(Theme.mutedInk)
                .padding(.leading, 4)
            content()
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
    }
}

#Preview {
    AboutView()
        .preferredColorScheme(.dark)
}
