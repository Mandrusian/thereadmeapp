import AppKit

/// Turns raw markdown in an NSTextStorage into a rendered look using attributes only.
/// The string itself is never touched, so saving is lossless. Syntax markers are
/// collapsed on every line except the one holding the caret.
@MainActor
final class MarkdownStyler {
    var theme: Theme
    var baseURL: URL?
    var availableWidth: CGFloat = 680
    /// Off in read mode, so no line shows its markers.
    var revealsCaretLine = true

    private let images: ImageStore

    private var storage = NSTextStorage()
    private var string = ""
    private var ns: NSString = ""
    private var activeLines = NSRange(location: 0, length: 0)
    private var counter = 0
    private(set) var hasImageLines = false

    init(theme: Theme, images: ImageStore) {
        self.theme = theme
        self.images = images
    }

    // MARK: Base attributes

    private var tiny: NSFont { .systemFont(ofSize: 0.1) }

    private var bodyFont: NSFont {
        theme.source ? theme.font(theme.size * 0.92, family: .mono) : theme.font(theme.size)
    }

    var bodyAttributes: [NSAttributedString.Key: Any] {
        [.font: bodyFont, .foregroundColor: Palette.text, .paragraphStyle: para()]
    }

    private func para(
        lineSpacing: CGFloat? = nil, before: CGFloat = 0, after: CGFloat = 0,
        head: CGFloat = 0, first: CGFloat? = nil, tail: CGFloat = 0,
        alignment: NSTextAlignment = .natural
    ) -> NSMutableParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = lineSpacing ?? theme.size * (theme.source ? 0.3 : 0.34)
        p.paragraphSpacingBefore = before
        p.paragraphSpacing = after
        p.headIndent = head
        p.firstLineHeadIndent = first ?? head
        p.tailIndent = tail
        p.alignment = alignment
        return p
    }

    // MARK: Entry

    private struct Line {
        let range: NSRange    // includes the line terminator
        let content: NSRange  // excludes it
        let text: String
    }

    func style(_ target: NSTextStorage, selection: NSRange) {
        storage = target
        string = target.string
        ns = string as NSString
        counter = 0
        hasImageLines = false

        let full = NSRange(location: 0, length: ns.length)
        let caret = NSRange(location: min(selection.location, ns.length), length: min(selection.length, max(0, ns.length - selection.location)))
        activeLines = revealsCaretLine ? ns.lineRange(for: caret) : NSRange(location: 0, length: 0)

        storage.beginEditing()
        storage.setAttributes(bodyAttributes, range: full)
        if ns.length > 0 {
            let lines = collectLines(full)
            if theme.source { styleSource(lines) } else { styleRendered(lines) }
        }
        storage.endEditing()
    }

    private func collectLines(_ full: NSRange) -> [Line] {
        var lines: [Line] = []
        ns.enumerateSubstrings(in: full, options: [.byLines, .substringNotRequired]) { _, content, enclosing, _ in
            lines.append(Line(range: enclosing, content: content, text: self.ns.substring(with: content)))
        }
        return lines
    }

    private func isActive(_ r: NSRange) -> Bool {
        guard activeLines.length > 0 else { return false }
        return r.location < NSMaxRange(activeLines) && activeLines.location < NSMaxRange(r)
    }

    private func nextID() -> Int {
        counter += 1
        return counter
    }

    // MARK: Fences

    private struct Fence {
        let char: Character
        let count: Int
        let lang: String
        let frontMatter: Bool

        static func parse(_ s: String, first: Bool) -> Fence? {
            if first, s.trimmingCharacters(in: .whitespaces) == "---" {
                return Fence(char: "-", count: 3, lang: "yaml", frontMatter: true)
            }
            let trimmed = s.drop(while: { $0 == " " })
            guard s.count - trimmed.count <= 3, let c = trimmed.first, c == "`" || c == "~" else { return nil }
            let run = trimmed.prefix(while: { $0 == c })
            guard run.count >= 3 else { return nil }
            let info = trimmed.dropFirst(run.count).trimmingCharacters(in: .whitespaces)
            if c == "`" && info.contains("`") { return nil }
            let lang = info.split(whereSeparator: { $0 == " " || $0 == "{" }).first.map { $0.lowercased() } ?? ""
            return Fence(char: c, count: run.count, lang: lang, frontMatter: false)
        }

        func closes(_ s: String) -> Bool {
            if frontMatter {
                let t = s.trimmingCharacters(in: .whitespaces)
                return t == "---" || t == "..."
            }
            let trimmed = s.drop(while: { $0 == " " })
            let run = trimmed.prefix(while: { $0 == char })
            return run.count >= count && trimmed.dropFirst(run.count).allSatisfy { $0 == " " }
        }
    }

    private func closingIndex(_ fence: Fence, in lines: [Line], after start: Int) -> Int? {
        var j = start + 1
        while j < lines.count {
            if fence.closes(lines[j].text) { return j }
            j += 1
        }
        return nil
    }

    // MARK: Rendered

    private func styleRendered(_ lines: [Line]) {
        var i = 0
        var centered = false
        var quoteID = 0
        var lastQuote = -2

        while i < lines.count {
            let line = lines[i]
            let text = line.text
            let active = isActive(line.range)

            if let fence = Fence.parse(text, first: i == 0) {
                if let close = closingIndex(fence, in: lines, after: i) {
                    codeBlock(lines, i, close, fence, closed: true)
                    i = close + 1
                    continue
                } else if !fence.frontMatter {
                    codeBlock(lines, i, lines.count - 1, fence, closed: false)
                    i = lines.count
                    continue
                }
            }

            if text.allSatisfy({ $0 == " " || $0 == "\t" }) {
                if !active { blank(line) }
                i += 1
                continue
            }

            if Rx.hr.firstMatch(in: string, options: [], range: line.content) != nil {
                rule(line, active: active)
                i += 1
                continue
            }

            if let h = Self.headingLevel(text) {
                heading(line, index: i, level: h.level, prefix: h.prefix, active: active)
                i += 1
                continue
            }

            if text.contains("|"), i + 1 < lines.count,
               Rx.tableSep.firstMatch(in: string, options: [], range: lines[i + 1].content) != nil {
                var end = i + 1
                while end + 1 < lines.count, lines[end + 1].text.contains("|") { end += 1 }
                table(lines, i, end)
                i = end + 1
                continue
            }

            if let m = Rx.quote.firstMatch(in: string, options: [], range: line.content) {
                if lastQuote != i - 1 { quoteID = nextID() }
                lastQuote = i
                quote(line, match: m, id: quoteID, active: active)
                i += 1
                continue
            }

            if let m = Rx.list.firstMatch(in: string, options: [], range: line.content) {
                list(line, match: m, active: active)
                i += 1
                continue
            }

            if let m = Rx.htmlHeading.firstMatch(in: string, options: [], range: line.content) {
                htmlHeading(line, match: m, centered: centered, active: active)
                i += 1
                continue
            }

            let lower = text.lowercased()
            if !lower.contains("<img"), Rx.tagOnly.firstMatch(in: string, options: [], range: line.content) != nil {
                if lower.contains("align=\"center\"") || lower.contains("align='center'") || lower.contains("<center") { centered = true }
                tagLine(line, active: active)
                if lower.contains("</p>") || lower.contains("</div>") || lower.contains("</center>") { centered = false }
                i += 1
                continue
            }

            if !active, let refs = imageRefs(in: text) {
                let states = refs.map { images.state(for: $0.src, base: baseURL) }
                let failed = states.contains { if case .failed = $0 { return true } else { return false } }
                if !failed {
                    imageLine(line, refs: refs, centered: centered)
                    i += 1
                    continue
                }
            }

            paragraph(line, centered: centered || lower.contains("align=\"center\""), active: active)
            i += 1
        }
    }

    // MARK: Block styles

    private func conceal(_ r: NSRange, active: Bool) {
        guard r.length > 0 else { return }
        if active {
            storage.addAttribute(.foregroundColor, value: Palette.marker, range: r)
        } else {
            storage.addAttributes([.foregroundColor: NSColor.clear, .font: tiny], range: r)
        }
    }

    private func blank(_ line: Line) {
        let h = theme.size * 0.42
        let p = para(lineSpacing: 0)
        p.minimumLineHeight = h
        p.maximumLineHeight = h
        storage.addAttributes([.font: tiny, .paragraphStyle: p], range: line.range)
    }

    private func rule(_ line: Line, active: Bool) {
        storage.addAttributes([.paragraphStyle: para(before: 6, after: 6), .mdBlock: "rule#\(nextID())"], range: line.range)
        storage.addAttribute(.foregroundColor, value: active ? Palette.marker : NSColor.clear, range: line.content)
    }

    private func codeBlock(_ lines: [Line], _ start: Int, _ end: Int, _ fence: Fence, closed: Bool) {
        let first = lines[start]
        let last = lines[end]
        let block = NSRange(location: first.range.location, length: NSMaxRange(last.range) - first.range.location)
        let active = isActive(block)
        let pad: CGFloat = 14
        let font = theme.font(theme.size * 0.86, family: .mono)

        storage.addAttributes([
            .font: font,
            .foregroundColor: Palette.text,
            .paragraphStyle: para(lineSpacing: 2, head: pad, tail: -pad),
            .mdBlock: "code#\(nextID())"
        ], range: block)

        func fenceLine(_ line: Line, opening: Bool) {
            let spacing: CGFloat = 16
            if active {
                storage.addAttributes([
                    .foregroundColor: Palette.marker,
                    .paragraphStyle: para(lineSpacing: 2, before: opening ? spacing : 0, after: opening ? 0 : spacing, head: pad, tail: -pad)
                ], range: line.range)
            } else {
                storage.addAttributes([
                    .font: tiny,
                    .foregroundColor: NSColor.clear,
                    .paragraphStyle: para(lineSpacing: 0, before: opening ? spacing : 0, after: opening ? 0 : spacing, head: pad, tail: -pad)
                ], range: line.range)
            }
        }

        fenceLine(first, opening: true)
        if closed { fenceLine(last, opening: false) }

        let bodyStart = start + 1
        let bodyEnd = closed ? end - 1 : end
        if bodyStart <= bodyEnd {
            let a = lines[bodyStart].range.location
            let b = NSMaxRange(lines[bodyEnd].content)
            let body = NSRange(location: a, length: b - a)
            CodeHighlighter.apply(to: storage, string: string, range: body, lang: fence.lang)
            if !fence.frontMatter {
                storage.addAttribute(.mdCode, value: CodeInfo(lang: fence.lang, code: ns.substring(with: body)), range: block)
            }
        }
    }

    static func headingLevel(_ t: String) -> (level: Int, prefix: Int)? {
        var n = 0
        for ch in t { if ch == "#" { n += 1 } else { break } }
        guard (1...6).contains(n) else { return nil }
        let rest = t.dropFirst(n)
        guard let f = rest.first, f == " " || f == "\t" else { return nil }
        let spaces = rest.prefix(while: { $0 == " " || $0 == "\t" }).count
        return (n, n + spaces)
    }

    private func applyHeading(level: Int, range: NSRange, index: Int) {
        let scale: [CGFloat] = [2.0, 1.6, 1.32, 1.14, 1.0, 0.92]
        let fs = theme.size * scale[level - 1]
        var attrs: [NSAttributedString.Key: Any] = [
            .font: theme.font(fs, weight: level <= 2 ? .bold : .semibold),
            .foregroundColor: level == 6 ? Palette.secondary : Palette.text,
            .paragraphStyle: para(lineSpacing: fs * 0.1, before: index == 0 ? 0 : fs * 0.3, after: fs * 0.1)
        ]
        if level <= 2 {
            attrs[.kern] = -fs * 0.012
            attrs[.mdBlock] = "under#\(nextID())"
        }
        storage.addAttributes(attrs, range: range)
    }

    private func heading(_ line: Line, index: Int, level: Int, prefix: Int, active: Bool) {
        applyHeading(level: level, range: line.range, index: index)
        conceal(NSRange(location: line.content.location, length: prefix), active: active)
        inline(NSRange(location: line.content.location + prefix, length: line.content.length - prefix), active: active)
    }

    private func htmlHeading(_ line: Line, match m: NSTextCheckingResult, centered: Bool, active: Bool) {
        let level = Int(ns.substring(with: m.range(at: 1))) ?? 1
        let attrs = ns.substring(with: m.range(at: 2)).lowercased()
        let content = m.range(at: 3)
        applyHeading(level: level, range: line.range, index: 1)
        if centered || attrs.contains("center") {
            let p = storage.attribute(.paragraphStyle, at: line.range.location, effectiveRange: nil) as? NSParagraphStyle
            if let copy = p?.mutableCopy() as? NSMutableParagraphStyle {
                copy.alignment = .center
                storage.addAttribute(.paragraphStyle, value: copy, range: line.range)
            }
        }
        conceal(NSRange(location: line.content.location, length: content.location - line.content.location), active: active)
        conceal(NSRange(location: NSMaxRange(content), length: NSMaxRange(line.content) - NSMaxRange(content)), active: active)
        inline(content, active: active)
    }

    private func tagLine(_ line: Line, active: Bool) {
        if active {
            storage.addAttribute(.foregroundColor, value: Palette.marker, range: line.content)
        } else {
            storage.addAttributes([.font: tiny, .foregroundColor: NSColor.clear, .paragraphStyle: para(lineSpacing: 0)], range: line.range)
        }
    }

    private func quote(_ line: Line, match m: NSTextCheckingResult, id: Int, active: Bool) {
        let marker = m.range(at: 1)
        let depth = ns.substring(with: marker).filter { $0 == ">" }.count
        let base = 18 + CGFloat(max(0, depth - 1)) * 14
        let markerWidth = active ? (ns.substring(with: marker) as NSString).size(withAttributes: [.font: bodyFont]).width : 0
        let indent = max(0, base - markerWidth)

        storage.addAttributes([
            .foregroundColor: Palette.secondary,
            .paragraphStyle: para(after: theme.size * 0.1, head: indent),
            .mdBlock: "quote#\(id)"
        ], range: line.range)
        conceal(marker, active: active)

        let rest = NSRange(location: NSMaxRange(marker), length: NSMaxRange(line.content) - NSMaxRange(marker))
        if let c = Rx.callout.firstMatch(in: string, options: [], range: rest) {
            storage.addAttributes([
                .foregroundColor: Palette.accent,
                .font: theme.font(theme.size * 0.9, weight: .semibold)
            ], range: c.range)
        }
        inline(rest, active: active)
    }

    private func list(_ line: Line, match m: NSTextCheckingResult, active: Bool) {
        let prefixRange = m.range
        let markerR = m.range(at: 2)
        let taskR = m.range(at: 4)
        let hasTask = taskR.location != NSNotFound
        let ordered = ns.substring(with: markerR).first?.isNumber ?? false
        let bulletKern = (!ordered && !hasTask) ? theme.size * 0.3 : 0

        let prefix = ns.substring(with: prefixRange)
        let width = (prefix as NSString).size(withAttributes: [.font: bodyFont]).width + bulletKern
        storage.addAttribute(.paragraphStyle, value: para(after: theme.size * 0.14, head: width, first: 0), range: line.range)

        let contentStart = NSMaxRange(prefixRange)
        let content = NSRange(location: contentStart, length: NSMaxRange(line.content) - contentStart)

        if ordered {
            storage.addAttribute(.foregroundColor, value: Palette.secondary, range: markerR)
        } else if hasTask {
            storage.addAttribute(.foregroundColor, value: active ? Palette.marker : NSColor.clear, range: markerR)
            let box = NSRange(location: taskR.location, length: 3)
            let checked = ns.substring(with: NSRange(location: taskR.location + 1, length: 1)).lowercased() == "x"
            if active {
                storage.addAttribute(.foregroundColor, value: Palette.marker, range: box)
            } else {
                storage.addAttributes([.mdCheckbox: checked, .foregroundColor: NSColor.clear], range: box)
            }
            if checked {
                storage.addAttributes([
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    .foregroundColor: Palette.secondary
                ], range: content)
            }
        } else if active {
            storage.addAttribute(.foregroundColor, value: Palette.accent, range: markerR)
        } else {
            storage.addAttributes([.mdBullet: true, .foregroundColor: NSColor.clear, .kern: bulletKern], range: markerR)
        }
        inline(content, active: active)
    }

    private func table(_ lines: [Line], _ start: Int, _ end: Int) {
        let id = "table#\(nextID())"
        let pad: CGFloat = 12
        let font = theme.font(theme.size * 0.88, family: .mono)
        for k in start...end {
            let line = lines[k]
            var attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .paragraphStyle: para(lineSpacing: 3, head: pad, tail: -pad),
                .mdBlock: id
            ]
            if k == start { attrs[.font] = theme.font(theme.size * 0.88, weight: .semibold, family: .mono) }
            storage.addAttributes(attrs, range: line.range)
            if k == start + 1 { storage.addAttribute(.foregroundColor, value: Palette.marker, range: line.content) }
            for (offset, ch) in line.text.utf16.enumerated() where ch == 124 {
                storage.addAttribute(.foregroundColor, value: Palette.marker, range: NSRange(location: line.content.location + offset, length: 1))
            }
        }
    }

    private func paragraph(_ line: Line, centered: Bool, active: Bool) {
        if centered {
            storage.addAttribute(.paragraphStyle, value: para(alignment: .center), range: line.range)
        }
        inline(line.content, active: active)
    }

    // MARK: Images

    private func imageRefs(in text: String) -> [ImageLine.Ref]? {
        let t = text as NSString
        let full = NSRange(location: 0, length: t.length)
        var found: [(Int, ImageLine.Ref)] = []
        var removed: [NSRange] = []

        Rx.image.enumerateMatches(in: text, options: [], range: full) { m, _, _ in
            guard let m else { return }
            found.append((m.range.location, .init(src: t.substring(with: m.range(at: 2)), alt: t.substring(with: m.range(at: 1)))))
            removed.append(m.range)
        }
        Rx.htmlImg.enumerateMatches(in: text, options: [], range: full) { m, _, _ in
            guard let m else { return }
            let tag = t.substring(with: m.range)
            guard let src = Self.attribute("src", in: tag) else { return }
            let ref = ImageLine.Ref(
                src: src,
                alt: Self.attribute("alt", in: tag) ?? "",
                width: Self.attribute("width", in: tag).flatMap { Double($0) }.map { CGFloat($0) },
                height: Self.attribute("height", in: tag).flatMap { Double($0) }.map { CGFloat($0) }
            )
            found.append((m.range.location, ref))
            removed.append(m.range)
        }
        guard !found.isEmpty else { return nil }

        let rest = NSMutableString(string: text)
        for r in removed.sorted(by: { $0.location > $1.location }) { rest.deleteCharacters(in: r) }
        var leftover = rest as String
        leftover = leftover.replacingOccurrences(of: #"\]\([^)]*\)"#, with: "", options: .regularExpression)
        leftover = leftover.replacingOccurrences(of: #"<[^>]*>"#, with: "", options: .regularExpression)
        leftover = leftover.replacingOccurrences(of: #"[\[\]\s]"#, with: "", options: .regularExpression)
        guard leftover.isEmpty else { return nil }
        return found.sorted { $0.0 < $1.0 }.map(\.1)
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        let rx = Rx.make("\\b\(name)\\s*=\\s*[\"']([^\"']+)[\"']", [.caseInsensitive])
        let t = tag as NSString
        guard let m = rx.firstMatch(in: tag, options: [], range: NSRange(location: 0, length: t.length)) else { return nil }
        return t.substring(with: m.range(at: 1))
    }

    private func imageLine(_ line: Line, refs: [ImageLine.Ref], centered: Bool) {
        hasImageLines = true
        let model = ImageLine(refs: refs, centered: centered, base: baseURL)
        let items = ImageLayout.items(for: model, store: images, available: availableWidth)
        let height = ImageLayout.rowHeight(items) + 12
        let p = para(lineSpacing: 0, after: 4)
        p.minimumLineHeight = height
        p.maximumLineHeight = height
        storage.addAttributes([
            .font: tiny,
            .foregroundColor: NSColor.clear,
            .paragraphStyle: p,
            .mdImages: model
        ], range: line.range)
    }

    // MARK: Inline

    private func intersects(_ list: [NSRange], _ r: NSRange) -> Bool {
        list.contains { NSIntersectionRange($0, r).length > 0 }
    }

    private func chip(_ r: NSRange, active: Bool, size: CGFloat) {
        guard r.length > 0 else { return }
        if active {
            storage.addAttributes([.foregroundColor: Palette.marker, .backgroundColor: Palette.inlineCodeBackground], range: r)
        } else {
            storage.addAttributes([
                .font: theme.font(size * 0.3, family: .mono),
                .foregroundColor: NSColor.clear,
                .backgroundColor: Palette.inlineCodeBackground
            ], range: r)
        }
    }

    private func addTraits(_ traits: NSFontDescriptor.SymbolicTraits, in range: NSRange) {
        var updates: [(NSRange, NSFont)] = []
        storage.enumerateAttribute(.font, in: range, options: []) { value, r, _ in
            if let f = value as? NSFont { updates.append((r, Theme.adding(traits, to: f))) }
        }
        for (r, f) in updates { storage.addAttribute(.font, value: f, range: r) }
    }

    private func emphasis(
        _ rx: NSRegularExpression, in r: NSRange, protected prot: [NSRange], active: Bool,
        traits: NSFontDescriptor.SymbolicTraits = [], strike: Bool = false
    ) {
        rx.enumerateMatches(in: string, options: [], range: r) { m, _, _ in
            guard let m else { return }
            let mark = m.range(at: 1)
            let content = m.range(at: 2)
            let close = NSRange(location: NSMaxRange(content), length: mark.length)
            if self.intersects(prot, mark) || self.intersects(prot, close) { return }
            if !traits.isEmpty { self.addTraits(traits, in: content) }
            if strike {
                self.storage.addAttributes([
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    .foregroundColor: Palette.secondary
                ], range: content)
            }
            self.conceal(mark, active: active)
            self.conceal(close, active: active)
        }
    }

    private func linkStyle(_ range: NSRange, url: String) {
        storage.addAttributes([
            .foregroundColor: Palette.accent,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .underlineColor: Palette.accent.withAlphaComponent(0.4),
            .mdURL: url
        ], range: range)
    }

    private func inline(_ r: NSRange, active: Bool) {
        guard r.length > 0 else { return }
        var prot: [NSRange] = []

        Rx.escape.enumerateMatches(in: string, options: [], range: r) { m, _, _ in
            guard let m else { return }
            conceal(NSRange(location: m.range.location, length: 1), active: active)
            prot.append(m.range(at: 1))
        }

        Rx.codeSpan.enumerateMatches(in: string, options: [], range: r) { m, _, _ in
            guard let m else { return }
            let open = m.range(at: 1)
            let content = m.range(at: 2)
            let base = (storage.attribute(.font, at: content.location, effectiveRange: nil) as? NSFont)?.pointSize ?? theme.size
            storage.addAttributes([
                .font: theme.font(base * 0.88, family: .mono),
                .foregroundColor: Palette.codeText,
                .backgroundColor: Palette.inlineCodeBackground
            ], range: content)
            chip(open, active: active, size: base)
            chip(NSRange(location: NSMaxRange(content), length: open.length), active: active, size: base)
            prot.append(m.range)
        }

        Rx.image.enumerateMatches(in: string, options: [], range: r) { m, _, _ in
            guard let m, !intersects(prot, m.range) else { return }
            let alt = m.range(at: 1)
            storage.addAttributes([.foregroundColor: Palette.accent], range: alt)
            addTraits(.italic, in: alt)
            conceal(NSRange(location: m.range.location, length: 2), active: active)
            let tail = NSRange(location: NSMaxRange(alt), length: NSMaxRange(m.range) - NSMaxRange(alt))
            conceal(tail, active: active)
            prot.append(tail)
        }

        Rx.link.enumerateMatches(in: string, options: [], range: r) { m, _, _ in
            guard let m, !intersects(prot, NSRange(location: m.range.location, length: 1)) else { return }
            let text = m.range(at: 1)
            linkStyle(text, url: ns.substring(with: m.range(at: 2)))
            conceal(NSRange(location: m.range.location, length: 1), active: active)
            let tail = NSRange(location: NSMaxRange(text), length: NSMaxRange(m.range) - NSMaxRange(text))
            conceal(tail, active: active)
            prot.append(tail)
        }

        Rx.autolink.enumerateMatches(in: string, options: [], range: r) { m, _, _ in
            guard let m, !intersects(prot, m.range) else { return }
            let url = m.range(at: 1)
            linkStyle(url, url: ns.substring(with: url))
            conceal(NSRange(location: m.range.location, length: 1), active: active)
            conceal(NSRange(location: NSMaxRange(m.range) - 1, length: 1), active: active)
            prot.append(m.range)
        }

        Rx.bareURL.enumerateMatches(in: string, options: [], range: r) { m, _, _ in
            guard let m, !intersects(prot, m.range) else { return }
            linkStyle(m.range, url: ns.substring(with: m.range))
            prot.append(m.range)
        }

        emphasis(Rx.boldItalic, in: r, protected: prot, active: active, traits: [.bold, .italic])
        emphasis(Rx.bold, in: r, protected: prot, active: active, traits: .bold)
        emphasis(Rx.italicStar, in: r, protected: prot, active: active, traits: .italic)
        emphasis(Rx.italicUnderscore, in: r, protected: prot, active: active, traits: .italic)
        emphasis(Rx.strike, in: r, protected: prot, active: active, strike: true)

        Rx.htmlTag.enumerateMatches(in: string, options: [], range: r) { m, _, _ in
            guard let m, !intersects(prot, m.range) else { return }
            let tag = ns.substring(with: m.range)
            guard !tag.contains("://"), !tag.contains("@") else { return }
            conceal(m.range, active: active)
        }
    }

    // MARK: Source mode

    private func styleSource(_ lines: [Line]) {
        var fence: Fence?
        for (i, line) in lines.enumerated() {
            if let open = fence {
                storage.addAttribute(.foregroundColor, value: Palette.codeText, range: line.range)
                if open.closes(line.text) { fence = nil }
                continue
            }
            if let f = Fence.parse(line.text, first: i == 0) {
                fence = f
                storage.addAttribute(.foregroundColor, value: Palette.marker, range: line.range)
                continue
            }
            if let h = Self.headingLevel(line.text) {
                storage.addAttributes([
                    .foregroundColor: Palette.accent,
                    .font: theme.font(theme.size * 0.92, weight: .bold, family: .mono)
                ], range: line.content)
                _ = h
                continue
            }
            if let m = Rx.quote.firstMatch(in: string, options: [], range: line.content) {
                storage.addAttribute(.foregroundColor, value: Palette.secondary, range: line.content)
                storage.addAttribute(.foregroundColor, value: Palette.marker, range: m.range)
            } else if let m = Rx.list.firstMatch(in: string, options: [], range: line.content) {
                storage.addAttribute(.foregroundColor, value: Palette.accent, range: m.range)
            }
            Rx.codeSpan.enumerateMatches(in: string, options: [], range: line.content) { m, _, _ in
                if let r = m?.range { storage.addAttribute(.foregroundColor, value: Palette.codeText, range: r) }
            }
            Rx.link.enumerateMatches(in: string, options: [], range: line.content) { m, _, _ in
                if let r = m?.range { storage.addAttribute(.foregroundColor, value: Palette.accent, range: r) }
            }
        }
    }
}
