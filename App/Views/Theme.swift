import SwiftUI
import Observation

/// One full set of app colours. The role names are kept from the first palette so nothing else has to change:
/// `night` is the screen background (and the text colour on accent buttons), `surface` cards, `emerald` progress and actions,
/// `gold` highlights and the tint, `ink` main text, `inkMuted` secondary text.
/// Every palette keeps text at 4.5:1 contrast or better on its background, its cards and its accent buttons.
struct Palette {
    let night: Color
    let surface: Color
    let surfaceRaised: Color
    let hairline: Color
    let emerald: Color
    let mint: Color
    let gold: Color
    let goldDeep: Color
    let ink: Color
    let inkMuted: Color
    /// Light or dark system chrome (lists, keyboards, alerts) to match the palette.
    let scheme: ColorScheme
}

private extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

/// The colour themes offered in Settings. Saved on this device only; not part of backups.
enum AppTheme: String, CaseIterable, Identifiable {
    case tide, forest, ember, dusk, graphite, daylight

    var id: String { rawValue }

    var name: String {
        switch self {
        case .tide: return "Tide"
        case .forest: return "Forest"
        case .ember: return "Ember"
        case .dusk: return "Dusk"
        case .graphite: return "Graphite"
        case .daylight: return "Daylight"
        }
    }

    var detail: String {
        switch self {
        case .tide: return "Deep ocean with aqua and coral"
        case .forest: return "Pine green with amber"
        case .ember: return "Charcoal with orange and gold"
        case .dusk: return "Evening violet with pink"
        case .graphite: return "Neutral grey with blue"
        case .daylight: return "Light, for bright rooms and sunshine"
        }
    }

    var palette: Palette {
        switch self {
        case .tide:
            return Palette(night: Color(rgb: 0x0B2230), surface: Color(rgb: 0x12313F), surfaceRaised: Color(rgb: 0x183B4B),
                           hairline: Color(rgb: 0x21495A), emerald: Color(rgb: 0x2EC4B6), mint: Color(rgb: 0x7BE3D6),
                           gold: Color(rgb: 0xFF7A59), goldDeep: Color(rgb: 0xD9583A), ink: Color(rgb: 0xEEF8F8),
                           inkMuted: Color(rgb: 0x93B6BF), scheme: .dark)
        case .forest:
            return Palette(night: Color(rgb: 0x0E1C15), surface: Color(rgb: 0x15281E), surfaceRaised: Color(rgb: 0x1B3226),
                           hairline: Color(rgb: 0x2A4535), emerald: Color(rgb: 0x4FC985), mint: Color(rgb: 0x9BE3B5),
                           gold: Color(rgb: 0xF2B84B), goldDeep: Color(rgb: 0xD69B2C), ink: Color(rgb: 0xEFF6F1),
                           inkMuted: Color(rgb: 0xA2BBAA), scheme: .dark)
        case .ember:
            return Palette(night: Color(rgb: 0x161417), surface: Color(rgb: 0x201D22), surfaceRaised: Color(rgb: 0x29252C),
                           hairline: Color(rgb: 0x3A343E), emerald: Color(rgb: 0xF2894A), mint: Color(rgb: 0xF8B98C),
                           gold: Color(rgb: 0xFFD166), goldDeep: Color(rgb: 0xE2B13F), ink: Color(rgb: 0xF6F2EE),
                           inkMuted: Color(rgb: 0xB8AFA8), scheme: .dark)
        case .dusk:
            return Palette(night: Color(rgb: 0x17132B), surface: Color(rgb: 0x201B3A), surfaceRaised: Color(rgb: 0x282146),
                           hairline: Color(rgb: 0x3A3160), emerald: Color(rgb: 0xA78BFA), mint: Color(rgb: 0xC9BBFD),
                           gold: Color(rgb: 0xF7A6D0), goldDeep: Color(rgb: 0xE781B6), ink: Color(rgb: 0xF3F0FF),
                           inkMuted: Color(rgb: 0xB4ACD6), scheme: .dark)
        case .graphite:
            return Palette(night: Color(rgb: 0x101214), surface: Color(rgb: 0x191C1F), surfaceRaised: Color(rgb: 0x212529),
                           hairline: Color(rgb: 0x2F353A), emerald: Color(rgb: 0x5AAEF8), mint: Color(rgb: 0x9ACCFA),
                           gold: Color(rgb: 0xF5C542), goldDeep: Color(rgb: 0xD9A92A), ink: Color(rgb: 0xF2F4F6),
                           inkMuted: Color(rgb: 0xA6AEB6), scheme: .dark)
        case .daylight:
            return Palette(night: Color(rgb: 0xF4F6F7), surface: Color(rgb: 0xFFFFFF), surfaceRaised: Color(rgb: 0xEBF0F2),
                           hairline: Color(rgb: 0xCDD6DB), emerald: Color(rgb: 0x0B6E66), mint: Color(rgb: 0x0A6478),
                           gold: Color(rgb: 0xB93B0C), goldDeep: Color(rgb: 0x92300C), ink: Color(rgb: 0x0F2830),
                           inkMuted: Color(rgb: 0x4A5F68), scheme: .light)
        }
    }
}

/// The chosen theme. A view that reads a theme colour in its body redraws when the theme changes,
/// because Observation tracks the read through these static colours.
@Observable
final class ThemeStore {
    static let shared = ThemeStore()
    static let defaultsKey = "appTheme"

    private(set) var theme: AppTheme

    private init() {
        theme = AppTheme(rawValue: UserDefaults.standard.string(forKey: Self.defaultsKey) ?? "") ?? .tide
    }

    func select(_ newTheme: AppTheme) {
        guard newTheme != theme else { return }
        theme = newTheme
        UserDefaults.standard.set(newTheme.rawValue, forKey: Self.defaultsKey)
    }

    var palette: Palette { theme.palette }
}

extension Color {
    static var night: Color { ThemeStore.shared.palette.night }
    static var surface: Color { ThemeStore.shared.palette.surface }
    static var surfaceRaised: Color { ThemeStore.shared.palette.surfaceRaised }
    static var hairline: Color { ThemeStore.shared.palette.hairline }
    static var emerald: Color { ThemeStore.shared.palette.emerald }
    static var gold: Color { ThemeStore.shared.palette.gold }
    static var goldDeep: Color { ThemeStore.shared.palette.goldDeep }
    static var ink: Color { ThemeStore.shared.palette.ink }
    static var inkMuted: Color { ThemeStore.shared.palette.inkMuted }
    /// The far end of the main gradient.
    static var mint: Color { ThemeStore.shared.palette.mint }
}

extension LinearGradient {
    /// Main buttons and progress: the action colour into its partner.
    static var brand: LinearGradient { LinearGradient(colors: [Color.emerald, Color.mint], startPoint: .leading, endPoint: .trailing) }
    static var night: LinearGradient { LinearGradient(colors: [Color.surfaceRaised, Color.night], startPoint: .top, endPoint: .bottom) }
}

/// A raised card on the background.
struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.hairline, lineWidth: 1))
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }

    /// Lists and forms on the themed background.
    func themedList() -> some View {
        self.scrollContentBackground(.hidden)
            .background(Color.night.ignoresSafeArea())
            .listRowBackground(Color.surface)
    }
}

/// Thin progress bar in the main gradient.
struct BrandProgress: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.hairline)
                Capsule().fill(LinearGradient.brand)
                    .frame(width: max(6, g.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 6)
        .animation(.snappy, value: value)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(min(max(value, 0), 1) * 100)) percent")
    }
}

/// The colour theme choice in Settings: a small preview of each theme; a tap applies it straight away.
struct ThemePicker: View {
    private let store = ThemeStore.shared
    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 12)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(AppTheme.allCases) { theme in
                swatch(theme)
            }
        }
        .padding(.vertical, 6)
    }

    private func swatch(_ theme: AppTheme) -> some View {
        let p = theme.palette
        let selected = store.theme == theme
        return Button {
            withAnimation(.easeInOut(duration: 0.25)) { store.select(theme) }
        } label: {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(p.night)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 5) {
                            Capsule()
                                .fill(LinearGradient(colors: [p.emerald, p.mint], startPoint: .leading, endPoint: .trailing))
                                .frame(width: 38, height: 7)
                            Capsule().fill(p.ink).frame(width: 30, height: 5)
                            Capsule().fill(p.inkMuted).frame(width: 22, height: 5)
                        }
                        .padding(10)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Circle().fill(p.gold).frame(width: 16, height: 16).padding(8)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.hairline, lineWidth: 1))
                    .frame(height: 64)
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(selected ? Color.gold : Color.clear, lineWidth: 2.5))
                HStack(spacing: 4) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.gold)
                            .accessibilityHidden(true)
                    }
                    Text(theme.name)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(theme.name) theme")
        .accessibilityHint(theme.detail)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("theme-\(theme.rawValue)")
    }
}

extension View {
    /// The filled main button: the theme's dark (or light) background colour as the label, so the text stays readable
    /// on every accent (white text on the coral accent was below 3:1).
    func prominentButton() -> some View {
        buttonStyle(.borderedProminent).foregroundStyle(Color.night)
    }
}

extension View {
    /// A bar pinned to the bottom of a screen (set logging, undo, save), in the theme's raised colour with a hairline on top,
    /// in place of the grey system material that didn't match the themes.
    func themedBar() -> some View {
        background(Color.surfaceRaised.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Rectangle().fill(Color.hairline).frame(height: 1).accessibilityHidden(true) }
    }
}

extension View {
    /// The tab bar in the theme's card colour, so it matches the screens above it.
    func themedTabBar() -> some View {
        toolbarBackground(Color.surface, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
    }
}
