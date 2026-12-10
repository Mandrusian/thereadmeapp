import Foundation

enum Rx {
    static func make(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            fatalError("Bad pattern \(pattern): \(error)")
        }
    }

    // Blocks
    static let list = make(#"^([ \t]*)([-*+]|\d{1,9}[.)])([ \t]+)(\[[ xX]\][ \t]+)?"#)
    static let hr = make(#"^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$"#)
    static let quote = make(#"^[ \t]{0,3}((?:>[ \t]?)+)"#)
    static let tableSep = make(#"^\s*\|?\s*:?-{3,}:?\s*(?:\|\s*:?-{3,}:?\s*)*\|?\s*$"#)
    static let callout = make(#"^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]"#, [.caseInsensitive])
    static let htmlHeading = make(#"^\s*<h([1-6])([^>]*)>(.*)</h\1>\s*$"#, [.caseInsensitive])
    static let tagOnly = make(#"^\s*(?:<[^>\n]+>\s*)+$"#)
    static let htmlImg = make(#"<img\b[^>]*>"#, [.caseInsensitive])

    static let attributes: [String: NSRegularExpression] = Dictionary(uniqueKeysWithValues: ["src", "alt", "width", "height"].map {
        ($0, make("\\b\($0)\\s*=\\s*[\"']([^\"']+)[\"']", [.caseInsensitive]))
    })

    // Inline
    static let escape = make(#"\\([\\`*_{}\[\]()#+\-.!|<>~])"#)
    static let codeSpan = make(#"(?<!`)(`+)(?!`)(.+?)(?<!`)\1(?!`)"#)
    static let image = make(#"!\[([^\]]*)\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)"#)
    static let link = make(#"(?<!!)\[([^\]\n]+)\]\(\s*<?([^)\s>]*)>?(?:\s+"[^"]*")?\s*\)"#)
    static let autolink = make(#"<(https?://[^>\s]+)>"#)
    static let bareURL = make(#"(?<![\(\[<"'=/\w])https?://[^\s<>\)\]"']*[^\s<>\)\]"'.,;:!?]"#)
    static let boldItalic = make(#"(\*\*\*|___)(?=\S)(.+?)(?<=\S)\1"#)
    static let bold = make(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
    static let italicStar = make(#"(?<![\*\\])(\*)(?![\s\*])(.+?)(?<![\s\*\\])\1(?!\*)"#)
    static let italicUnderscore = make(#"(?<![\w\\])(_)(?![\s_])(.+?)(?<![\s_\\])\1(?!\w)"#)
    static let strike = make(#"(~~)(?=\S)(.+?)(?<=\S)\1"#)
    static let htmlTag = make(#"</?[A-Za-z][^>\n]*>"#)
}
