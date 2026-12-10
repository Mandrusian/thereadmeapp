import Foundation

/// Attached to a fenced code block so the editor can copy or run it.
@MainActor
final class CodeInfo: NSObject {
    let lang: String
    let code: String
    private(set) lazy var language: CodeRunner.Language? = CodeRunner.language(for: lang, code: code)

    init(lang: String, code: String) {
        self.lang = lang
        self.code = code
    }
}
