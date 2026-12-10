import AppKit

/// Small language-agnostic highlighter: keywords, numbers, strings, comments.
@MainActor
enum CodeHighlighter {
    private static let keywords: Set<String> = [
        "func", "fn", "def", "function", "let", "var", "const", "mut", "val", "if", "else", "elif", "for", "while",
        "loop", "in", "do", "done", "then", "fi", "case", "esac", "switch", "match", "return", "break", "continue",
        "import", "from", "use", "mod", "package", "export", "as", "struct", "enum", "class", "interface", "trait",
        "impl", "protocol", "extension", "type", "typealias", "public", "private", "static", "async", "await", "try",
        "catch", "throw", "throws", "guard", "defer", "new", "self", "this", "super", "true", "false", "nil", "null",
        "None", "True", "False", "pub", "crate", "where", "with", "yield", "lambda", "not", "and", "or", "is",
        "echo", "export", "sudo", "cd", "git", "npm", "cargo", "swift", "brew", "install", "run", "build"
    ]

    private static let word = Rx.make(#"\b[A-Za-z_][A-Za-z0-9_]*\b"#)
    private static let number = Rx.make(#"\b\d+(?:\.\d+)?\b"#)
    private static let quoted = Rx.make(#""(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'"#)
    private static let slashComment = Rx.make(#"//.*$"#, [.anchorsMatchLines])
    private static let hashComment = Rx.make(#"(?:^|\s)#.*$"#, [.anchorsMatchLines])
    private static let dashComment = Rx.make(#"--.*$"#, [.anchorsMatchLines])

    private static let plain: Set<String> = ["", "text", "txt", "md", "markdown", "plain", "output", "console"]

    static func apply(to storage: NSTextStorage, string: String, range: NSRange, lang: String) {
        guard range.length > 0, !plain.contains(lang) else { return }

        func paint(_ rx: NSRegularExpression, _ color: NSColor, where keep: ((String) -> Bool)? = nil) {
            rx.enumerateMatches(in: string, options: [], range: range) { match, _, _ in
                guard let r = match?.range else { return }
                if let keep, !keep((string as NSString).substring(with: r)) { return }
                storage.addAttribute(.foregroundColor, value: color, range: r)
            }
        }

        paint(word, Palette.keyword) { keywords.contains($0) }
        paint(number, Palette.number)
        paint(quoted, Palette.string)
        if lang != "json" { paint(slashComment, Palette.marker) }
        if !["css", "json", "js", "javascript", "ts", "typescript", "swift", "rust", "rs", "c", "cpp", "java", "go"].contains(lang) {
            paint(hashComment, Palette.marker)
        }
        if ["sql", "lua", "haskell", "hs"].contains(lang) { paint(dashComment, Palette.marker) }
    }
}
