import SwiftUI
import TranslateCore
import UIKit

// MARK: - Aurora design language
//
// Glose's visual system: neutral, calm surfaces with a single luminous accent — the "aurora"
// gradient (deep teal-green → jade → mint, taken from the app icon). The gradient is reserved for things that are *alive*:
// the primary action, AI output, the active selection, and the listening orb. Everything else
// stays quiet so live text is always the hero.

// MARK: - Themes

/// RGB triplet helper so palettes stay readable.
private func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }

/// Colors for one theme. `deep → mid → light` is the brand gradient (matching that theme's icon);
/// `tint` is the solid accent for text/controls; the rest tint neutral surfaces.
struct ThemePalette {
    let deep: Color
    let mid: Color
    let light: Color
    let tint: Color
    let tintBright: Color
    let cardDark: UIColor
    let canvasDark: UIColor
    let canvasLight: UIColor

    static func of(_ theme: AppTheme) -> ThemePalette {
        switch theme {
        case .green:
            // Sampled from the app icon: deep teal-green → jade → mint.
            return ThemePalette(
                deep: rgb(0.04, 0.48, 0.38), mid: rgb(0.09, 0.66, 0.52), light: rgb(0.18, 0.80, 0.62),
                tint: rgb(0.02, 0.49, 0.40), tintBright: rgb(0.17, 0.80, 0.63),
                cardDark: UIColor(red: 0.075, green: 0.115, blue: 0.105, alpha: 0.78),
                canvasDark: UIColor(red: 0.030, green: 0.052, blue: 0.046, alpha: 1),
                canvasLight: UIColor(red: 0.963, green: 0.975, blue: 0.970, alpha: 1))
        case .blue:
            return ThemePalette(
                deep: rgb(0.114, 0.306, 0.847), mid: rgb(0.231, 0.510, 0.965), light: rgb(0.220, 0.741, 0.973),
                tint: rgb(0.114, 0.388, 0.847), tintBright: rgb(0.30, 0.64, 1.0),
                cardDark: UIColor(red: 0.075, green: 0.095, blue: 0.140, alpha: 0.78),
                canvasDark: UIColor(red: 0.030, green: 0.040, blue: 0.068, alpha: 1),
                canvasLight: UIColor(red: 0.960, green: 0.970, blue: 0.986, alpha: 1))
        case .gold:
            return ThemePalette(
                deep: rgb(0.62, 0.40, 0.06), mid: rgb(0.83, 0.60, 0.16), light: rgb(0.96, 0.78, 0.34),
                tint: rgb(0.69, 0.45, 0.08), tintBright: rgb(0.93, 0.70, 0.22),
                cardDark: UIColor(red: 0.125, green: 0.105, blue: 0.070, alpha: 0.78),
                canvasDark: UIColor(red: 0.060, green: 0.050, blue: 0.030, alpha: 1),
                canvasLight: UIColor(red: 0.978, green: 0.970, blue: 0.952, alpha: 1))
        }
    }
}

/// The active theme. Set from `Settings.appTheme` at the root before the view tree is built;
/// the root is re-identified on change so every view re-reads these colors.
enum ThemeStore {
    nonisolated(unsafe) static var current: AppTheme = .green
    static var palette: ThemePalette { ThemePalette.of(current) }
}

extension Color {
    // Brand gradient stops of the active theme (names kept from the original green design).
    static var auroraDeep: Color { ThemeStore.palette.deep }
    static var auroraJade: Color { ThemeStore.palette.mid }
    static var auroraMint: Color { ThemeStore.palette.light }

    /// Hairline used around glass surfaces.
    static let glassStroke = Color.primary.opacity(0.07)

    /// Raised card surface that reads as frosted on top of the ambient backdrop.
    static var auroraCard: Color {
        let dark = ThemeStore.palette.cardDark
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : UIColor(white: 1, alpha: 0.80)
        })
    }

    /// Base canvas below the ambient glows.
    static var auroraCanvas: Color {
        let p = ThemeStore.palette
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? p.canvasDark : p.canvasLight
        })
    }
}

enum Aurora {
    static var colors: [Color] { [.auroraDeep, .auroraJade, .auroraMint] }

    static var linear: LinearGradient {
        LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }

    static var diagonal: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var angular: AngularGradient {
        AngularGradient(colors: colors + [colors[0]], center: .center)
    }

    static var recording: LinearGradient {
        LinearGradient(colors: [Color(red: 1, green: 0.27, blue: 0.33), Color(red: 1, green: 0.48, blue: 0.29)],
                       startPoint: .leading, endPoint: .trailing)
    }

    /// Subtle gradient stroke for AI-related surfaces.
    static var hairline: LinearGradient {
        LinearGradient(colors: colors.map { $0.opacity(0.55) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Ambient backdrop

/// Calm canvas with two soft aurora glows. Purely decorative; never intercepts touches.
struct AuroraBackdrop: View {
    var intensity: Double = 1
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let strength = (scheme == .dark ? 0.22 : 0.10) * intensity
            ZStack {
                Color.auroraCanvas
                Circle()
                    .fill(Color.auroraDeep.opacity(strength))
                    .frame(width: max(w, 420) * 0.95)
                    .blur(radius: 90)
                    .offset(x: -w * 0.38, y: -h * 0.42)
                Circle()
                    .fill(Color.auroraMint.opacity(strength * 0.85))
                    .frame(width: max(w, 420) * 0.8)
                    .blur(radius: 100)
                    .offset(x: w * 0.42, y: -h * 0.30)
                Circle()
                    .fill(Color.auroraJade.opacity(strength * 0.55))
                    .frame(width: max(w, 420) * 0.7)
                    .blur(radius: 110)
                    .offset(x: w * 0.1, y: h * 0.48)
            }
            .frame(width: w, height: h)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

extension View {
    /// Places the ambient aurora canvas behind the view (and hides List/Form default backgrounds).
    func auroraBackground(intensity: Double = 1) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(AuroraBackdrop(intensity: intensity))
    }

    /// Frosted card surface with a hairline border and a soft lift.
    func glassCard(cornerRadius: CGFloat = 20, highlighted: Bool = false) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.auroraCard)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(highlighted ? AnyShapeStyle(Aurora.hairline) : AnyShapeStyle(Color.glassStroke),
                                  lineWidth: highlighted ? 1.2 : 1)
            )
            .shadow(color: .black.opacity(0.05), radius: 14, y: 6)
    }

    /// Surface for live translation output: the same frosted card, washed with a faint jade
    /// tint and a solid jade hairline, so it reads as "the result" without fighting the backdrop.
    func translationSurface(cornerRadius: CGFloat = 22) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background(
                shape.fill(Color.auroraCard)
                    .background(.ultraThinMaterial, in: shape)
                    .overlay(
                        shape.fill(LinearGradient(
                            colors: [Color.auroraJade.opacity(0.11), Color.auroraMint.opacity(0.03)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ))
                    )
            )
            .overlay(shape.strokeBorder(Color.auroraJade.opacity(0.24), lineWidth: 1))
            .shadow(color: Color.auroraDeep.opacity(0.08), radius: 16, y: 6)
    }

    /// Floating glass capsule (chips, docks). Uses Liquid Glass on iOS 26+.
    @ViewBuilder
    func glassCapsule(interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: Capsule())
            } else {
                self.glassEffect(.regular, in: Capsule())
            }
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.glassStroke, lineWidth: 1))
        }
    }

    /// Fills an SF Symbol / text with the aurora gradient.
    func auroraForeground() -> some View {
        self.foregroundStyle(Aurora.diagonal)
    }
}

// MARK: - Chips

/// Uniform pill used across the Live toolbar and composer. `active` lights it with the brand tint.
struct AuroraChip<Label: View>: View {
    var active: Bool = false
    var prominent: Bool = false
    let action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .font(.caption.weight(.semibold))
                .foregroundStyle(prominent && active ? AnyShapeStyle(.white) : (active ? AnyShapeStyle(Color.jade) : AnyShapeStyle(.primary)))
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background {
                    if prominent && active {
                        Capsule().fill(Aurora.linear)
                    } else if active {
                        Capsule().fill(Color.jade.opacity(0.13))
                    } else {
                        Capsule().fill(Color.auroraCard)
                    }
                }
                .overlay(
                    Capsule().strokeBorder(active ? Color.jade.opacity(prominent ? 0 : 0.28) : Color.glassStroke, lineWidth: 1)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Primary action

/// Luminous capsule for the single most important action on a screen.
struct AuroraPrimaryButtonStyle: ButtonStyle {
    var isRecording: Bool = false
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 18 : 24)
            .padding(.vertical, compact ? 10 : 13)
            .background {
                Capsule().fill(isRecording ? Aurora.recording : Aurora.linear)
            }
            .overlay(
                Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 1).blendMode(.overlay)
            )
            .shadow(color: (isRecording ? Color.red : Color.auroraJade).opacity(0.38), radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Circular glass icon button for secondary actions in docks.
struct GlassIconButton: View {
    let systemName: String
    var tint: Color = .secondary
    var size: CGFloat = 38
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(Color.primary.opacity(0.06), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Listening orb

/// The living centerpiece of the idle Live screen: a slowly rotating aurora ring around a glass
/// core holding the current mode's glyph. Respects Reduce Motion.
struct AuroraOrb: View {
    var symbol: String
    var size: CGFloat = 132
    @State private var spin = false
    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .fill(Aurora.angular)
                .frame(width: size, height: size)
                .blur(radius: 26)
                .opacity(breathe ? 0.55 : 0.35)
                .rotationEffect(.degrees(spin ? 360 : 0))

            Circle()
                .strokeBorder(Aurora.angular, lineWidth: 2.5)
                .frame(width: size * 0.78, height: size * 0.78)
                .rotationEffect(.degrees(spin ? -360 : 0))

            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: size * 0.70, height: size * 0.70)
                .overlay(Circle().fill(Color.auroraCard))
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))

            Image(systemName: symbol)
                .font(.system(size: size * 0.27, weight: .semibold))
                .auroraForeground()
                .symbolRenderingMode(.hierarchical)
        }
        .frame(width: size, height: size)
        .scaleEffect(breathe ? 1.03 : 0.98)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 14).repeatForever(autoreverses: false)) { spin = true }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { breathe = true }
        }
        .accessibilityHidden(true)
    }
}

/// Small gradient "sparkle" badge marking AI-generated content.
struct AISparkleBadge: View {
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: "sparkles")
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Aurora.diagonal, in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

/// What Apple Intelligence can do in Glose on this device ("AI Q&A, meeting summaries, photo questions,
/// and translation in N languages").
enum AppleIntelligenceText {
    static func features(in lang: AppLanguage) -> String {
        let count = AppleIntelligenceEngine.supportedLanguageCodes.count
        return AppleIntelligenceEngine.supportsImages
            ? trf("系统内置，无需下载：AI 问答、会议总结、看图提问，并可翻译 {0} 种语言。", en: "Built in, no download: AI Q&A, meeting summaries, photo questions and translation in {0} languages.", "\(count)", in: lang)
            : trf("系统内置，无需下载：AI 问答、会议总结，并可翻译 {0} 种语言。", en: "Built in, no download: AI Q&A, meeting summaries and translation in {0} languages.", "\(count)", in: lang)
    }
}

/// Apple Intelligence row: name, status, and — when it's off or not ready — how to turn it on.
struct AppleIntelligenceStatusRow: View {
    let lang: AppLanguage

    var body: some View {
        let status = AppleIntelligenceEngine.status
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "apple.intelligence")
                .font(.title3)
                .foregroundStyle(status.isAvailable ? Color.jade : Color.secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(AppleIntelligenceEngine.name(in: lang))
                        .font(.subheadline.weight(.semibold))
                    if status.isAvailable {
                        Text(tr("已就绪", en: "Ready", in: lang))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.jade)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.jade.opacity(0.12), in: Capsule())
                    }
                }
                Text(status.isAvailable ? AppleIntelligenceText.features(in: lang) : status.message(in: lang))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let guide = status.guide(in: lang) {
                    Label(guide, systemImage: "gearshape")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}

/// Small card shown while the first local AI model load compiles Metal shaders (≈30–40 s), with a live timer.
/// Purely informational: it never blocks touches.
struct LLMWarmupCard: View {
    @ObservedObject var monitor: LLMWarmupMonitor = .shared
    let lang: AppLanguage

    var body: some View {
        ZStack {
            if let started = monitor.startedAt {
                card(started: started)
            }
        }
        .animation(.snappy(duration: 0.3), value: monitor.startedAt)
    }

    private func card(started: Date) -> some View {
            HStack(alignment: .center, spacing: 12) {
                AISparkleBadge(size: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("首次启用 AI 模型", en: "Starting AI for the First Time", in: lang))
                        .font(.subheadline.weight(.semibold))
                    Text(tr("正在优化系统，大约需要 30–40 秒，请稍候。", en: "Optimizing for this device — about 30–40 seconds. Please wait.", in: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                TimelineView(.periodic(from: started, by: 1)) { context in
                    let secs = max(0, Int(context.date.timeIntervalSince(started)))
                    HStack(spacing: 4) {
                        Image(systemName: "timer")
                        Text(verbatim: String(format: "%d:%02d", secs / 60, secs % 60))
                            .monospacedDigit()
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.jade)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.jade.opacity(0.12), in: Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: 520)
            .glassCard(cornerRadius: 20)
            .padding(.horizontal, 16)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityElement(children: .combine)
    }
}

/// Plain "Glose" wordmark (text only) for the iPad sidebar.
struct GloseWordmark: View {
    var size: CGFloat = 20

    var body: some View {
        Text(verbatim: "Glose")
            .font(.system(size: size, weight: .bold, design: .rounded))
            .tracking(-0.3)
            .foregroundStyle(.primary)
    }
}

/// Uppercase micro-label used as section eyebrow.
struct EyebrowLabel: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .tracking(0.8)
            .textCase(.uppercase)
            .foregroundStyle(tint)
            .lineLimit(1)
    }
}

extension View {
    /// Shared surface for every toolbar chip: quiet glass when idle, tinted when on,
    /// full aurora gradient for the one "prominent" active state (e.g. System Audio, Cinema).
    func chipSurface(active: Bool = false, prominent: Bool = false) -> some View {
        self
            .background {
                if active && prominent {
                    Capsule().fill(Aurora.linear)
                } else if active {
                    Capsule().fill(Color.jade.opacity(0.13))
                } else {
                    Capsule().fill(Color.auroraCard)
                }
            }
            .overlay(
                Capsule().strokeBorder(
                    active ? Color.jade.opacity(prominent ? 0 : 0.26) : Color.glassStroke,
                    lineWidth: 1
                )
            )
    }
}

/// Centers scrollable content in a comfortable reading column on iPad: the List/Form itself is
/// capped at `maxWidth` and centered in the detail column (apply backgrounds *outside* this
/// modifier so they still fill the whole column under the floating sidebar).
private struct ReadableContentMargins: ViewModifier {
    var maxWidth: CGFloat

    func body(content: Content) -> some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            content
                .frame(maxWidth: maxWidth)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}

extension View {
    func readableContentWidth(_ maxWidth: CGFloat = 860) -> some View {
        modifier(ReadableContentMargins(maxWidth: maxWidth))
    }
}

extension View {
    /// Turns off iOS 26's automatic scroll-edge shading, which draws a soft shadow band under the
    /// navigation bar. Glose's screens already fade naturally into the aurora backdrop.
    @ViewBuilder
    func hideScrollEdgeShade() -> some View {
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectHidden(true, for: .all)
        } else {
            self
        }
    }
}
