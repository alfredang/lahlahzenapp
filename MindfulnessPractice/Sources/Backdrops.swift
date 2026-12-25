import SwiftUI

/// The animated backgrounds behind the practice screen. Chosen in Settings or from
/// the Practice top bar; persisted as `rawValue` in `PracticeSettings.backdropId`.
enum Backdrop: String, CaseIterable, Identifiable {
    case aurora, breathingOrb, ripples, starryNight, oceanWaves, fireflies

    var id: String { rawValue }

    func title(in language: AppLanguage) -> String {
        switch self {
        case .aurora: language.t("Aurora", "极光")
        case .breathingOrb: language.t("Breathing Orb", "呼吸光球")
        case .ripples: language.t("Ripples", "涟漪")
        case .starryNight: language.t("Starry Night", "星空")
        case .oceanWaves: language.t("Ocean Waves", "海浪")
        case .fireflies: language.t("Fireflies", "萤火虫")
        }
    }

    var icon: String {
        switch self {
        case .aurora: "wind"
        case .breathingOrb: "smallcircle.filled.circle"
        case .ripples: "drop"
        case .starryNight: "moon.stars"
        case .oceanWaves: "water.waves"
        case .fireflies: "sparkle"
        }
    }
}

/// Renders the chosen backdrop. Every style scales with its frame, so the same view
/// works full-screen and as a Settings thumbnail.
struct BackdropView: View {
    let style: Backdrop

    var body: some View {
        Group {
            switch style {
            case .aurora: MoodAnimationView()
            case .breathingOrb: BreathingOrbBackdrop()
            case .ripples: RipplesBackdrop()
            case .starryNight: StarryNightBackdrop()
            case .oceanWaves: OceanWavesBackdrop()
            case .fireflies: FirefliesBackdrop()
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Shared helpers

/// A Canvas redrawn ~30×/s from the wall clock: cheap, smooth, and stateless.
private struct AnimatedCanvas: View {
    let draw: (inout GraphicsContext, CGSize, Double) -> Void

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
                draw(&context, size, t)
            }
        }
    }
}

/// Deterministic pseudo-random value in 0..<1 for (index, salt) — layouts never jump.
private func rand(_ i: Int, _ salt: Int = 0) -> Double {
    var z = UInt64(bitPattern: Int64(i &* 7_919 &+ salt &* 104_729)) &+ 0x9E37_79B9_7F4A_7C15
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    z ^= z >> 31
    return Double(z >> 11) / Double(UInt64(1) << 53)
}

private func fillGradient(_ ctx: inout GraphicsContext, _ size: CGSize, _ top: Color, _ bottom: Color) {
    ctx.fill(Path(CGRect(origin: .zero, size: size)),
             with: .linearGradient(Gradient(colors: [top, bottom]),
                                   startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
}

private func glow(_ ctx: inout GraphicsContext, at c: CGPoint, radius r: CGFloat, _ color: Color, _ alpha: Double) {
    guard r > 0.5, alpha > 0.001 else { return }
    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
             with: .radialGradient(Gradient(colors: [color.opacity(alpha), color.opacity(0)]),
                                   center: c, startRadius: 0, endRadius: r))
}

/// Smooth 0→1→0 ease used for breathing motions.
private func ease(_ x: Double) -> Double { (1 - cos(.pi * min(max(x, 0), 1))) / 2 }

// MARK: - Breathing Orb

/// A soft orb that swells for 4 s and settles for 6 s — a gentle breathing pacer.
private struct BreathingOrbBackdrop: View {
    var body: some View {
        AnimatedCanvas { ctx, size, t in
            fillGradient(&ctx, size, Theme.orbTop, Theme.orbBottom)
            let m = min(size.width, size.height)
            let c = CGPoint(x: size.width / 2, y: size.height * 0.46)
            let p = t.truncatingRemainder(dividingBy: 10)
            let breath = p < 4 ? ease(p / 4) : 1 - ease((p - 4) / 6)
            let r = m * (0.17 + 0.11 * breath)

            glow(&ctx, at: c, radius: r * 2.6, Theme.glow, 0.10 + 0.06 * breath)
            glow(&ctx, at: c, radius: r * 1.7, Theme.glow, 0.20 + 0.10 * breath)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                     with: .radialGradient(Gradient(colors: [Theme.orbCore.opacity(0.75), Theme.glow.opacity(0.30)]),
                                           center: CGPoint(x: c.x - r * 0.25, y: c.y - r * 0.3),
                                           startRadius: 0, endRadius: r * 1.2))
            let ring = r * (1.12 + 0.05 * breath)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - ring, y: c.y - ring, width: 2 * ring, height: 2 * ring)),
                       with: .color(.white.opacity(0.10 + 0.10 * breath)), lineWidth: max(m / 390, 0.5))
        }
    }
}

// MARK: - Ripples

/// Rings spreading slowly across a still pond, seen at a low angle.
private struct RipplesBackdrop: View {
    var body: some View {
        AnimatedCanvas { ctx, size, t in
            fillGradient(&ctx, size, Theme.pondTop, Theme.pondBottom)
            let m = max(size.width, size.height)
            let c = CGPoint(x: size.width / 2, y: size.height * 0.52)
            glow(&ctx, at: c, radius: m * 0.45, Theme.ripple, 0.08)

            let period = 3.4, life = 15.0
            let newest = floor(t / period)
            for j in 0..<Int(life / period) + 1 {
                let age = t - (newest - Double(j)) * period
                let p = age / life
                guard p >= 0, p < 1 else { continue }
                let r = m * (0.02 + 0.62 * p)
                let alpha = pow(1 - p, 1.6) * 0.5 * min(1, age / 0.8)
                let rect = CGRect(x: c.x - r, y: c.y - r * 0.38, width: 2 * r, height: 2 * r * 0.38)
                ctx.stroke(Path(ellipseIn: rect), with: .color(Theme.ripple.opacity(alpha)),
                           lineWidth: max(m / 390, 0.4) * (0.8 + 1.6 * (1 - p)))
            }
            // the drop that starts each ring
            let since = t - newest * period
            glow(&ctx, at: c, radius: m * 0.03, .white, max(0, 0.5 - since * 0.4))
        }
    }
}

// MARK: - Starry Night

/// Twinkling stars wheeling very slowly over a violet horizon.
private struct StarryNightBackdrop: View {
    private let count = 1_400   // ~100 are on screen at any moment

    var body: some View {
        AnimatedCanvas { ctx, size, t in
            fillGradient(&ctx, size, Theme.nightTop, Theme.nightBottom)
            let k = max(min(size.width, size.height) / 390, 0.3)
            glow(&ctx, at: CGPoint(x: size.width / 2, y: size.height * 1.05),
                 radius: max(size.width, size.height) * 0.6, Theme.horizon, 0.35)

            // The sky turns about a pole below the screen. Stars fill only the ring
            // of sky that can pass over the screen, spread evenly by area.
            let pole = CGPoint(x: size.width * 0.5, y: size.height * 1.4)
            let inner = size.height * 0.35
            let outer = hypot(size.width * 0.5, size.height * 1.4) + 8
            let spin = t * 0.004
            for i in 0..<count {
                let radius = sqrt(inner * inner + rand(i, 1) * (outer * outer - inner * inner))
                let angle = rand(i, 2) * 2 * .pi + spin
                let x = pole.x + radius * cos(angle)
                let y = pole.y + radius * sin(angle)
                guard x > -4, x < size.width + 4, y > -4, y < size.height + 4 else { continue }
                let bright = rand(i, 3) > 0.9
                let twinkle = 0.55 + 0.45 * sin(t * (0.6 + rand(i, 4) * 1.6) + rand(i, 5) * 6.28)
                let d = (bright ? 2.4 : 0.8 + rand(i, 6) * 1.2) * k
                let p = CGPoint(x: x, y: y)
                if bright { glow(&ctx, at: p, radius: d * 4, Theme.star, 0.25 * twinkle) }
                ctx.fill(Path(ellipseIn: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)),
                         with: .color(Theme.star.opacity(0.35 + 0.6 * twinkle)))
            }

            // A rare, faint shooting star (about every 25 s, for 1.4 s).
            let cycle = 25.0, n = floor(t / cycle), local = t - n * cycle
            if local < 1.4 {
                let seed = Int(n.truncatingRemainder(dividingBy: 10_000))
                let start = CGPoint(x: size.width * (0.2 + 0.6 * rand(seed, 7)), y: size.height * (0.05 + 0.25 * rand(seed, 8)))
                let len = size.width * 0.35
                let head = CGPoint(x: start.x - len * local / 1.4, y: start.y + len * 0.45 * local / 1.4)
                let tail = CGPoint(x: head.x + 60 * k, y: head.y - 27 * k)
                var path = Path(); path.move(to: tail); path.addLine(to: head)
                let fade = sin(.pi * local / 1.4)
                ctx.stroke(path, with: .linearGradient(Gradient(colors: [Theme.star.opacity(0), Theme.star.opacity(0.7 * fade)]),
                                                       startPoint: tail, endPoint: head), lineWidth: 1.2 * k)
            }
        }
    }
}

// MARK: - Ocean Waves

/// Layered swells rolling under a low moon.
private struct OceanWavesBackdrop: View {
    var body: some View {
        AnimatedCanvas { ctx, size, t in
            fillGradient(&ctx, size, Theme.duskTop, Theme.duskBottom)
            let m = min(size.width, size.height)
            glow(&ctx, at: CGPoint(x: size.width * 0.5, y: size.height * 0.30), radius: m * 0.55, Theme.moonGlow, 0.16)
            glow(&ctx, at: CGPoint(x: size.width * 0.5, y: size.height * 0.30), radius: m * 0.07, Theme.moonGlow, 0.55)

            let swell = sin(t * 2 * .pi / 10) // one slow 10 s breath for the whole sea
            for (i, color) in Theme.waves.enumerated() {
                let layer = Double(i)
                let baseY = size.height * (0.50 + 0.085 * layer) + m * 0.012 * swell
                let amp = m * (0.014 + 0.007 * layer)
                let wavelength = size.width * (1.25 - 0.12 * layer)
                let speed = 0.22 + 0.07 * layer
                let phase = rand(i, 9) * 6.28
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height))
                var x: CGFloat = 0
                while x <= size.width + 4 {
                    let u = Double(x) / Double(wavelength) * 2 * .pi
                    let y = baseY + amp * sin(u + t * speed + phase) + amp * 0.45 * sin(u * 1.9 - t * speed * 0.7 + phase)
                    path.addLine(to: CGPoint(x: x, y: y))
                    x += 4
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.closeSubpath()
                ctx.fill(path, with: .color(color.opacity(0.92)))
            }
        }
    }
}

// MARK: - Fireflies

/// Warm points of light drifting and blinking in a dark wood.
private struct FirefliesBackdrop: View {
    private let count = 26

    var body: some View {
        AnimatedCanvas { ctx, size, t in
            fillGradient(&ctx, size, Theme.forestTop, Theme.forestBottom)
            let k = max(min(size.width, size.height) / 390, 0.3)
            glow(&ctx, at: CGPoint(x: size.width / 2, y: size.height * 0.75),
                 radius: max(size.width, size.height) * 0.5, Theme.glow, 0.07)
            for i in 0..<count {
                let cx = size.width * (0.08 + 0.84 * rand(i, 11))
                let cy = size.height * (0.15 + 0.75 * rand(i, 12))
                let f1 = 0.05 + 0.08 * rand(i, 13), f2 = 0.11 + 0.10 * rand(i, 14)
                let x = cx + size.width * 0.10 * sin(t * f1 + rand(i, 15) * 6.28) + size.width * 0.04 * sin(t * f2 * 1.3)
                let y = cy + size.height * 0.06 * cos(t * f2 + rand(i, 16) * 6.28) + size.height * 0.03 * sin(t * f1 * 1.7)
                let blink = pow(max(0, sin(t * (0.35 + 0.4 * rand(i, 17)) + rand(i, 18) * 6.28)), 2)
                let p = CGPoint(x: x, y: y)
                glow(&ctx, at: p, radius: 16 * k * (0.6 + 0.4 * blink), Theme.firefly, 0.10 + 0.40 * blink)
                let d = 2.2 * k
                ctx.fill(Path(ellipseIn: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)),
                         with: .color(Theme.firefly.opacity(0.25 + 0.75 * blink)))
            }
        }
    }
}

#Preview {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))]) {
            ForEach(Backdrop.allCases) { b in
                BackdropView(style: b).frame(height: 180).clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding()
    }
    .background(.black)
}
