import AppKit

/// Light and dark colors, resolved at draw time so appearance changes need no restyle.
@MainActor
enum Palette {
    static let background = dynamic(light: 0xFBFBFA, dark: 0x16181C)
    static let text = dynamic(light: 0x1C1F24, dark: 0xD7DBE2)
    static let secondary = dynamic(light: 0x5C6370, dark: 0x9BA2AF)
    static let marker = dynamic(light: 0xA3A9B5, dark: 0x5E6573)
    static let accent = dynamic(light: 0x2F55D4, dark: 0x8AA4FF)
    static let codeText = dynamic(light: 0x0E6B66, dark: 0x74D6C9)
    static let codeBackground = dynamic(light: 0xEFF1F4, dark: 0x1F2329)
    static let inlineCodeBackground = dynamic(light: 0xE8EBEF, dark: 0x262B33)
    static let rule = dynamic(light: 0xDCDFE5, dark: 0x2D323A)
    static let quoteBar = dynamic(light: 0xC3C9D4, dark: 0x3C434E)
    static let keyword = dynamic(light: 0x8A3FB5, dark: 0xC79BFF)
    static let string = dynamic(light: 0x2E7D32, dark: 0x9BD38B)
    static let number = dynamic(light: 0xB5630E, dark: 0xF0B072)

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
