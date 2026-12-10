/// The built-in colours as light and dark hex pairs. Custom themes fall back to these for any key they leave out.
enum PaletteDefaults {
    static let keys = ["background", "text", "secondary", "marker", "accent", "codeText", "codeBackground",
                       "inlineCodeBackground", "rule", "quoteBar", "keyword", "string", "number"]

    static let table: [String: (light: UInt32, dark: UInt32)] = [
        "background": (0xFBFBFA, 0x16181C),
        "text": (0x1C1F24, 0xD7DBE2),
        "secondary": (0x5C6370, 0x9BA2AF),
        "marker": (0xA3A9B5, 0x5E6573),
        "accent": (0x2F55D4, 0x8AA4FF),
        "codeText": (0x0E6B66, 0x74D6C9),
        "codeBackground": (0xEFF1F4, 0x1F2329),
        "inlineCodeBackground": (0xE8EBEF, 0x262B33),
        "rule": (0xDCDFE5, 0x2D323A),
        "quoteBar": (0xC3C9D4, 0x3C434E),
        "keyword": (0x8A3FB5, 0xC79BFF),
        "string": (0x2E7D32, 0x9BD38B),
        "number": (0xB5630E, 0xF0B072),
    ]
}
