import AppKit

enum ReadingFont: String, CaseIterable, Identifiable {
    case sans, serif, mono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sans: "Sans"
        case .serif: "Serif"
        case .mono: "Mono"
        }
    }
}

struct Theme: Equatable {
    var family: ReadingFont
    var size: CGFloat
    var source: Bool
    /// Changes when an imported theme is switched, so the text gets restyled.
    var paletteID = ""

    func font(_ size: CGFloat, weight: NSFont.Weight = .regular, family: ReadingFont? = nil) -> NSFont {
        switch family ?? self.family {
        case .sans:
            return .systemFont(ofSize: size, weight: weight)
        case .serif:
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            if let descriptor = base.fontDescriptor.withDesign(.serif),
               let serif = NSFont(descriptor: descriptor, size: size) {
                return serif
            }
            return base
        case .mono:
            return .monospacedSystemFont(ofSize: size, weight: weight)
        }
    }

    static func adding(_ traits: NSFontDescriptor.SymbolicTraits, to font: NSFont) -> NSFont {
        let descriptor = font.fontDescriptor
        let merged = descriptor.symbolicTraits.union(traits)
        return NSFont(descriptor: descriptor.withSymbolicTraits(merged), size: font.pointSize) ?? font
    }
}

extension NSAttributedString.Key {
    static let mdBlock = NSAttributedString.Key("readme.block")
    static let mdURL = NSAttributedString.Key("readme.url")
    static let mdCheckbox = NSAttributedString.Key("readme.checkbox")
    static let mdBullet = NSAttributedString.Key("readme.bullet")
    static let mdImages = NSAttributedString.Key("readme.images")
    static let mdCode = NSAttributedString.Key("readme.code")
}
