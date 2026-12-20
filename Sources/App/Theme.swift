import SwiftUI
import AppKit
import CoreText

enum Theme {
    static let bgTop = Color(hex: 0x0b0c0e)
    static let bgBottom = Color(hex: 0x2a2d33)
    static let panel = Color.white.opacity(0.05)
    static let panelHi = Color.white.opacity(0.09)
    static let blue = Color(hex: 0x1352d8)
    static let orange = Color(hex: 0xf97316)
    static let coral = Color(hex: 0xff4757)
    static let yellow = Color(hex: 0xffb700)
    static let green = Color(hex: 0x04a33e)
    static let peach = Color(hex: 0xffcba4)
    static let text = Color.white.opacity(0.92)
    static let muted = Color.white.opacity(0.55)
    static let radiusBlock: CGFloat = 12
    static let radiusSection: CGFloat = 10
    static let radiusPanel: CGFloat = 10
    static let headerRowHeight: CGFloat = 40

    static var background: LinearGradient {
        LinearGradient(colors: [bgTop, bgBottom], startPoint: .top, endPoint: .bottom)
    }

    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .custom("Bricolage Grotesque", size: size).weight(weight)
    }
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Nunito", size: size).weight(weight)
    }

    static func registerFonts() {
        for name in ["BricolageGrotesque", "Nunito"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    static let logo: NSImage? = Bundle.main.url(forResource: "wondersound-white", withExtension: "svg").flatMap(NSImage.init(contentsOf:))
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
}

/// Wrapping row layout: proposes the full width to each child so nested flows can wrap too.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(ProposedViewSize(width: maxW, height: nil))
            if x > 0 && x + s.width > maxW { y += rowH + spacing; x = 0; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height); widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxW), height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x > bounds.minX && x + s.width > bounds.maxX { y += rowH + spacing; x = bounds.minX; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}

/// Visible press feedback: sinks and brightens while held.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? 0.18 : 0)
            .animation(.spring(response: 0.18, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct PanelStyle: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(12).background(RoundedRectangle(cornerRadius: Theme.radiusPanel).fill(Theme.panel))
    }
}
extension View { func panel() -> some View { modifier(PanelStyle()) } }

struct PillButton: ButtonStyle {
    var color: Color = Theme.panelHi
    var active = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(13, weight: .semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(active ? color : (configuration.isPressed ? Theme.panelHi.opacity(1.5) : Theme.panelHi)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? color : .clear, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .brightness(configuration.isPressed ? 0.15 : 0)
            .animation(.spring(response: 0.18, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
