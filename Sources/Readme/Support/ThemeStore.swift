import SwiftUI

/// Imported themes live as JSON files in ~/Library/Application Support/Readme/Themes.
@MainActor
@Observable
final class ThemeStore {
    static let shared = ThemeStore()

    private(set) var themes: [CustomTheme] = []
    var activeID: String {
        didSet { UserDefaults.standard.set(activeID, forKey: Pref.theme) }
    }
    var active: CustomTheme? { themes.first { $0.id == activeID } }

    let folder: URL

    private init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        // README_THEMES points the app at another folder, which is handy for trying themes without touching the real one
        if let override = ProcessInfo.processInfo.environment["README_THEMES"] {
            folder = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            folder = support.appendingPathComponent("Readme/Themes", isDirectory: true)
        }
        activeID = UserDefaults.standard.string(forKey: Pref.theme) ?? ""
        reload()
    }

    func reload() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Data(ThemeGuide.markdown.utf8).write(to: folder.appendingPathComponent("THEME-GUIDE.md"))
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        themes = files
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { try? JSONDecoder().decode(CustomTheme.self, from: Data(contentsOf: $0)) }
            .filter { $0.problems().isEmpty }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if !activeID.isEmpty, active == nil { activeID = "" }
    }

    /// Validates the file, copies it into the themes folder and switches to it.
    @discardableResult
    func importTheme(at url: URL) throws -> CustomTheme {
        let data = try Data(contentsOf: url)
        let theme: CustomTheme
        do {
            theme = try JSONDecoder().decode(CustomTheme.self, from: data)
        } catch {
            throw ThemeError(problems: ["This is not a valid theme file: \(Self.readable(error)). Check it against THEME-GUIDE.md."])
        }
        let problems = theme.problems()
        guard problems.isEmpty else { throw ThemeError(problems: problems) }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(theme).write(to: folder.appendingPathComponent("\(theme.id).json"))
        reload()
        activeID = theme.id
        return theme
    }

    func remove(_ theme: CustomTheme) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("\(theme.id).json"))
        if activeID == theme.id { activeID = "" }
        reload()
    }

    private static func readable(_ error: Error) -> String {
        if let e = error as? DecodingError {
            switch e {
            case .keyNotFound(let key, _): return "\"\(key.stringValue)\" is missing"
            case .typeMismatch(_, let c), .valueNotFound(_, let c): return "wrong type at \"\(c.codingPath.map(\.stringValue).joined(separator: "."))\""
            case .dataCorrupted: return "it is not valid JSON"
            @unknown default: break
            }
        }
        return error.localizedDescription
    }
}
