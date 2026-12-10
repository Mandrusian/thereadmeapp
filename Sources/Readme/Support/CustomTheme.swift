import AppKit

/// A theme file. Everything except the name and appearance is optional.
struct CustomTheme: Codable, Identifiable, Equatable {
    var name: String
    var appearance: String
    var font: String?
    var prism: Bool?
    var colors: [String: String]?

    var id: String { Self.slug(name) }
    var isDark: Bool { appearance == "dark" }
    var fontFamily: ReadingFont? { font.flatMap(ReadingFont.init(rawValue:)) }

    static func slug(_ name: String) -> String {
        let mapped = name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return String(mapped).split(separator: "-").joined(separator: "-")
    }

    static func parseHex(_ text: String) -> UInt32? {
        let t = text.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard t.count == 6 else { return nil }
        return UInt32(t, radix: 16)
    }

    /// The color for a palette key, falling back to the built-in color of the theme's appearance.
    func color(_ key: String) -> NSColor {
        if let text = colors?[key], let hex = Self.parseHex(text) { return NSColor(hex: hex) }
        guard let pair = PaletteDefaults.table[key] else { return .labelColor }
        return NSColor(hex: isDark ? pair.dark : pair.light)
    }

    /// Every problem in the file, so one pass tells the author everything to fix.
    func problems() -> [String] {
        var list: [String] = []
        if name.trimmingCharacters(in: .whitespaces).isEmpty { list.append("\"name\" is empty.") }
        if name.count > 40 { list.append("\"name\" is longer than 40 characters.") }
        if Self.slug(name).isEmpty { list.append("\"name\" needs at least one letter or number.") }
        if appearance != "light" && appearance != "dark" { list.append("\"appearance\" must be \"light\" or \"dark\".") }
        if let font, ReadingFont(rawValue: font) == nil { list.append("\"font\" must be \"sans\", \"serif\" or \"mono\".") }
        for (key, value) in (colors ?? [:]).sorted(by: { $0.key < $1.key }) {
            if !PaletteDefaults.keys.contains(key) {
                list.append("Unknown color \"\(key)\". Known keys: \(PaletteDefaults.keys.joined(separator: ", ")).")
            } else if Self.parseHex(value) == nil {
                list.append("Color \"\(key)\" is \"\(value)\", it must be a 6 digit hex value like \"#1A2B3C\".")
            }
        }
        return list
    }
}

struct ThemeError: LocalizedError {
    let problems: [String]

    var errorDescription: String? {
        problems.count == 1 ? problems[0] : "This theme has \(problems.count) problems:\n" + problems.map { "• \($0)" }.joined(separator: "\n")
    }
}
