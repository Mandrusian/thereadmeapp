import Foundation

struct Heading: Identifiable, Equatable {
    let location: Int
    let level: Int
    let title: String
    var id: Int { location }

    /// GitHub style anchor, used for `[link](#section)`.
    var slug: String {
        let lowered = title.lowercased()
        let kept = lowered.unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || $0 == " " || $0 == "-" || $0 == "_"
        }
        return String(String.UnicodeScalarView(kept)).replacingOccurrences(of: " ", with: "-")
    }
}

enum Outline {
    static func headings(in text: String) -> [Heading] {
        let ns = text as NSString
        var result: [Heading] = []
        var fence: (char: Character, count: Int)?
        var index = 0
        var lines: [String] = []
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byLines, .substringNotRequired]) { _, range, _, _ in
            lines.append(ns.substring(with: range))
        }
        // Front matter only counts when a closing line exists.
        var frontMatterEnd: Int?
        if lines.first?.trimmingCharacters(in: .whitespaces) == "---" {
            frontMatterEnd = lines.dropFirst().firstIndex { ["---", "..."].contains($0.trimmingCharacters(in: .whitespaces)) }
        }

        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byLines, .substringNotRequired]) { _, range, _, _ in
            defer { index += 1 }
            let line = ns.substring(with: range)
            let trimmed = line.drop(while: { $0 == " " })

            if let end = frontMatterEnd, index <= end { return }
            if let open = fence {
                let run = trimmed.prefix(while: { $0 == open.char })
                if run.count >= open.count, trimmed.dropFirst(run.count).allSatisfy({ $0 == " " }) { fence = nil }
                return
            }
            if let first = trimmed.first, first == "`" || first == "~" {
                let run = trimmed.prefix(while: { $0 == first })
                if run.count >= 3 {
                    fence = (first, run.count)
                    return
                }
            }

            var level = 0
            for ch in line { if ch == "#" { level += 1 } else { break } }
            guard (1...6).contains(level) else { return }
            let rest = line.dropFirst(level)
            guard rest.first == " " || rest.first == "\t" else { return }

            var title = rest.trimmingCharacters(in: .whitespaces)
            title = title.replacingOccurrences(of: #"\s+#+\s*$"#, with: "", options: .regularExpression)
            title = title.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            title = title.replacingOccurrences(of: #"[*_`~]"#, with: "", options: .regularExpression)
            guard !title.isEmpty else { return }
            result.append(Heading(location: range.location, level: level, title: title))
        }
        return result
    }
}
