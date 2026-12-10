import AppKit

/// Runs a code block in Terminal after the reader confirms. Nothing runs without that click.
@MainActor
enum CodeRunner {
    struct Language {
        let name: String
        let launch: String
        let fileExtension: String
        var isShell: Bool { fileExtension == "sh" }
    }

    private static let shells: [String: String] = [
        "bash": "bash", "sh": "bash", "shell": "bash", "console": "bash", "terminal": "bash",
        "shellscript": "bash", "zsh": "zsh"
    ]

    private static let interpreters: [String: Language] = [
        "python": .init(name: "Python", launch: "python3", fileExtension: "py"),
        "py": .init(name: "Python", launch: "python3", fileExtension: "py"),
        "python3": .init(name: "Python", launch: "python3", fileExtension: "py"),
        "javascript": .init(name: "JavaScript", launch: "node", fileExtension: "js"),
        "js": .init(name: "JavaScript", launch: "node", fileExtension: "js"),
        "node": .init(name: "JavaScript", launch: "node", fileExtension: "js"),
        "ruby": .init(name: "Ruby", launch: "ruby", fileExtension: "rb"),
        "rb": .init(name: "Ruby", launch: "ruby", fileExtension: "rb"),
        "php": .init(name: "PHP", launch: "php", fileExtension: "php"),
        "perl": .init(name: "Perl", launch: "perl", fileExtension: "pl"),
        "lua": .init(name: "Lua", launch: "lua", fileExtension: "lua"),
        "swift": .init(name: "Swift", launch: "swift", fileExtension: "swift"),
        "go": .init(name: "Go", launch: "go run", fileExtension: "go"),
        "applescript": .init(name: "AppleScript", launch: "osascript", fileExtension: "applescript")
    ]

    private static let commandWords: Set<String> = [
        "git", "cd", "ls", "npm", "npx", "pnpm", "yarn", "brew", "cargo", "swift", "make", "curl", "sudo",
        "pip", "pip3", "python3", "open", "mkdir", "cp", "mv", "chmod", "export", "echo", "docker", "gh"
    ]

    static func language(for lang: String, code: String) -> Language? {
        let key = lang.lowercased()
        if let shell = shells[key] { return Language(name: "shell", launch: shell, fileExtension: "sh") }
        if let language = interpreters[key] { return language }
        guard key.isEmpty else { return nil }

        // No language given: treat it as shell only when every line looks like a command.
        let lines = code.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }
        let looksLikeShell = lines.allSatisfy { line in
            if line.hasPrefix("$ ") || line.hasPrefix("./") || line.hasPrefix("#") { return true }
            let first = line.split(separator: " ").first.map(String.init) ?? ""
            return commandWords.contains(first)
        }
        return looksLikeShell ? Language(name: "shell", launch: "bash", fileExtension: "sh") : nil
    }

    static func copy(_ code: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
    }

    static func run(_ info: CodeInfo, workingDirectory: URL?) {
        guard let language = info.language else { return }
        var code = info.code
        if language.isShell { code = stripPrompts(code) }
        guard confirm(code, language: language) else { return }

        let dir = workingDirectory?.deletingLastPathComponent().path ?? NSHomeDirectory()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ReadmeRun", isDirectory: true)
        let id = UUID().uuidString
        let source = folder.appendingPathComponent("\(id).\(language.fileExtension)")
        let command = folder.appendingPathComponent("\(id).command")

        let script = """
        #!/bin/zsh -l
        cd \(quote(dir))
        \(language.launch) \(quote(source.path))
        status=$?
        echo
        echo "Exited with status $status. Press Return to close."
        read
        rm -f -- \(quote(source.path)) \(quote(command.path))
        """

        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try code.write(to: source, atomically: true, encoding: .utf8)
            try script.write(to: command, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: command.path)
            NSWorkspace.shared.open(command)
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    private static func stripPrompts(_ code: String) -> String {
        let lines = code.components(separatedBy: "\n")
        guard lines.contains(where: { $0.hasPrefix("$ ") }) else { return code }
        return lines.filter { $0.hasPrefix("$ ") }.map { String($0.dropFirst(2)) }.joined(separator: "\n")
    }

    private static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func confirm(_ code: String, language: Language) -> Bool {
        let lines = code.components(separatedBy: "\n")
        var preview = lines.prefix(10).joined(separator: "\n")
        if preview.count > 600 { preview = String(preview.prefix(600)) + "..." }
        if lines.count > 10 { preview += "\n... \(lines.count - 10) more lines" }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Run this \(language.name) code?"
        alert.informativeText = "\(preview)\n\nIt opens in Terminal and runs with your permissions. Only run code you trust."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Run")
        return alert.runModal() == .alertSecondButtonReturn
    }
}
