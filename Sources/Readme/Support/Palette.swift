import AppKit

/// Colors used by the editor. Built-in ones are light and dark dynamic colors, resolved at draw time.
/// An imported theme replaces them with its own fixed colors.
@MainActor
enum Palette {
    static var background: NSColor { color("background") }
    static var text: NSColor { color("text") }
    static var secondary: NSColor { color("secondary") }
    static var marker: NSColor { color("marker") }
    static var accent: NSColor { color("accent") }
    static var codeText: NSColor { color("codeText") }
    static var codeBackground: NSColor { color("codeBackground") }
    static var inlineCodeBackground: NSColor { color("inlineCodeBackground") }
    static var rule: NSColor { color("rule") }
    static var quoteBar: NSColor { color("quoteBar") }
    static var keyword: NSColor { color("keyword") }
    static var string: NSColor { color("string") }
    static var number: NSColor { color("number") }

    private static let builtIn: [String: NSColor] = Dictionary(uniqueKeysWithValues: PaletteDefaults.table.map {
        ($0.key, dynamic(light: $0.value.light, dark: $0.value.dark))
    })

    private static func color(_ key: String) -> NSColor {
        if let theme = ThemeStore.shared.active { return theme.color(key) }
        return builtIn[key] ?? .labelColor
    }

    static func dynamic(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
