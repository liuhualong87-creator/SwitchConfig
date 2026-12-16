import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

enum Theme {
    static let bg = Color(hex: 0x08101D)
    static let bgDeep = Color(hex: 0x050B14)
    static let card = Color(hex: 0x101B2D)
    static let cardAlt = Color(hex: 0x0C1626)
    static let border = Color(hex: 0x1D2E45)
    static let borderStrong = Color(hex: 0x2A425F)
    static let text = Color(hex: 0xE8F1FB)
    static let textSub = Color(hex: 0x93A7BF)
    static let textFaint = Color(hex: 0x5F7691)
    static let accent = Color(hex: 0x2DD4BF)
    static let accentDeep = Color(hex: 0x0F766E)
    static let cyan = Color(hex: 0x38BDF8)
    static let blue = Color(hex: 0x3B82F6)
    static let warn = Color(hex: 0xFBBF24)
    static let danger = Color(hex: 0xF87171)
    static let ok = Color(hex: 0x34D399)
    static let purple = Color(hex: 0xA78BFA)
    static let overlay = Color(hex: 0x02060C, alpha: 0.82)
    static let terminalBg = Color(hex: 0x04090F)

    static let okTint = Color(hex: 0x12352E)
    static let warnTint = Color(hex: 0x3A2E12)
    static let dangerTint = Color(hex: 0x3B1B1D)
    static let cyanTint = Color(hex: 0x122A3A)
    static let accentTint = Color(hex: 0x0F2A28)
    static let purpleTint = Color(hex: 0x231B3A)
    static let inputFill = Color(hex: 0x0C1626)

    static let mono = Font.system(size: 11, weight: .regular, design: .monospaced)
    static let monoSmall = Font.system(size: 10, weight: .regular, design: .monospaced)

    static func configureAppearance() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(Theme.bgDeep)
        let normal: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor(Theme.textFaint)]
        let selected: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor(Theme.accent)]
        tab.stackedLayoutAppearance.normal.iconColor = UIColor(Theme.textFaint)
        tab.stackedLayoutAppearance.normal.titleTextAttributes = normal
        tab.stackedLayoutAppearance.selected.iconColor = UIColor(Theme.accent)
        tab.stackedLayoutAppearance.selected.titleTextAttributes = selected
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(Theme.bg)
        nav.shadowColor = UIColor(Theme.border)
        nav.titleTextAttributes = [.foregroundColor: UIColor(Theme.text)]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor(Theme.text)]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
    }
}

struct Card<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }
}

enum ButtonTone {
    case primary
    case accent
    case ghost
    case danger
    case warn
}

struct PrimaryButton: View {
    let label: String
    var tone: ButtonTone = .primary
    var active: Bool = true
    var compact: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: {
            if active { action() }
        }) {
            Text(label)
                .font(.system(size: compact ? 13 : 15, weight: .medium))
                .foregroundColor(foreground)
                .padding(.horizontal, compact ? 14 : 18)
                .frame(height: compact ? 36 : 46)
                .frame(maxWidth: compact ? nil : CGFloat.infinity)
                .background(background)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(tone == .ghost ? Theme.borderStrong : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(!active)
    }

    private var background: Color {
        guard active else { return Color(hex: 0x172437) }
        switch tone {
        case .danger: return Color(hex: 0x7F1D1D)
        case .warn: return Color(hex: 0x5C4410)
        case .ghost: return Theme.card
        case .accent: return Theme.accent
        case .primary: return Color(hex: 0x0E7490)
        }
    }

    private var foreground: Color {
        guard active else { return Theme.textFaint }
        switch tone {
        case .accent: return Color(hex: 0x04231F)
        case .ghost: return Theme.textSub
        default: return Theme.text
        }
    }
}

enum PillTone {
    case ok
    case info
    case warn
    case danger
    case muted

    var foreground: Color {
        switch self {
        case .ok: return Theme.ok
        case .info: return Theme.cyan
        case .warn: return Theme.warn
        case .danger: return Theme.danger
        case .muted: return Theme.textFaint
        }
    }

    var background: Color {
        switch self {
        case .ok: return Theme.okTint
        case .info: return Theme.cyanTint
        case .warn: return Theme.warnTint
        case .danger: return Theme.dangerTint
        case .muted: return Theme.cardAlt
        }
    }
}

struct StatusPill: View {
    let text: String
    var tone: PillTone = .info

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(tone.foreground)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tone.background)
            .cornerRadius(999)
            .overlay(
                Capsule().stroke(tone.foreground.opacity(0.35), lineWidth: 1)
            )
    }
}

struct Field: View {
    let label: String
    var placeholder: String = ""
    @Binding var text: String
    var required = false
    var numeric = false
    var secure = false
    var helper = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 3) {
                Text(label)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSub)
                if required {
                    Text("*")
                        .font(.system(size: 13))
                        .foregroundColor(Theme.danger)
                }
            }
            Group {
                if secure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                        .keyboardType(numeric ? .numberPad : .default)
                }
            }
            .font(.system(size: 13))
            .foregroundColor(Theme.text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Theme.inputFill)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Theme.borderStrong, lineWidth: 1)
            )
            if !helper.isEmpty {
                Text(helper)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct SectionTitle: View {
    let text: String
    var hint: String = ""

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.accent)
                .frame(width: 3, height: 16)
            Text(text)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(Theme.text)
            Spacer()
            if !hint.isEmpty {
                Text(hint)
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
            }
        }
        .padding(.vertical, 4)
    }
}

struct EmptyState: View {
    let text: String
    var glyph: String = "-"

    var body: some View {
        VStack(spacing: 10) {
            Text(glyph)
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(Theme.textFaint)
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(Theme.textFaint)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
    }
}
