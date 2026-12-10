import AppKit

@MainActor
final class MarkdownTextView: NSTextView {
    let mdLayout: MarkdownLayoutManager

    var baseURL: URL?
    var onGeometryChange: (() -> Void)?
    var onExitEdit: (() -> Void)?
    private var lastWidth: CGFloat = 0
    var maxReadingWidth: CGFloat = 720 {
        didSet { if oldValue != maxReadingWidth { updateInsets() } }
    }

    static func make() -> MarkdownTextView {
        let storage = NSTextStorage()
        let layout = MarkdownLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        return MarkdownTextView(layout: layout, container: container)
    }

    private init(layout: MarkdownLayoutManager, container: NSTextContainer) {
        mdLayout = layout
        super.init(frame: .zero, textContainer: container)
        configure()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func configure() {
        isRichText = false
        importsGraphics = false
        allowsUndo = true
        usesFindBar = true
        isIncrementalSearchingEnabled = true
        usesFontPanel = false
        usesRuler = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false

        drawsBackground = true
        backgroundColor = Palette.background
        insertionPointColor = Palette.accent
        selectedTextAttributes = [.backgroundColor: Palette.accent.withAlphaComponent(0.25)]

        isVerticallyResizable = true
        isHorizontallyResizable = false
        autoresizingMask = [.width]
        minSize = NSSize(width: 0, height: 0)
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textContainerInset = NSSize(width: 32, height: 56)
    }

    // MARK: Layout

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateInsets()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    private func updateInsets() {
        let width = bounds.width
        guard width > 0 else { return }
        let column = min(maxReadingWidth, max(240, width - 64))
        let side = max(32, ((width - column) / 2).rounded())
        let widthChanged = abs(width - lastWidth) > 0.5
        lastWidth = width
        if abs(textContainerInset.width - side) > 0.5 {
            textContainerInset = NSSize(width: side, height: 56)
            onGeometryChange?()
        } else if widthChanged {
            onGeometryChange?()
        }
    }

    // MARK: Editing helpers

    /// `force` lets read mode toggle a checkbox even though the view is not editable.
    private func replace(_ range: NSRange, with string: String, force: Bool = false) {
        let wasEditable = isEditable
        if force { isEditable = true }
        defer { isEditable = wasEditable }
        guard shouldChangeText(in: range, replacementString: string) else { return }
        textStorage?.replaceCharacters(in: range, with: string)
        didChangeText()
    }

    private func fullRange(_ s: String) -> NSRange {
        NSRange(location: 0, length: (s as NSString).length)
    }

    /// Range of the line holding `location`, without its line terminator.
    private func lineContentRange(at location: Int) -> NSRange {
        let ns = string as NSString
        let line = ns.lineRange(for: NSRange(location: min(location, ns.length), length: 0))
        var length = line.length
        while length > 0 {
            let ch = ns.character(at: line.location + length - 1)
            if ch == 10 || ch == 13 { length -= 1 } else { break }
        }
        return NSRange(location: line.location, length: length)
    }

    private struct ListLine {
        let indent: String
        let marker: String
        let ordered: Bool
        let number: Int
        let isTask: Bool
        let prefixLength: Int
        let content: String

        var nextPrefix: String {
            let head = ordered ? "\(number + 1)\(marker.last.map(String.init) ?? ".")" : marker
            return indent + head + " " + (isTask ? "[ ] " : "")
        }
    }

    private func parseList(_ line: String) -> ListLine? {
        let ns = line as NSString
        guard let m = Rx.list.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let marker = ns.substring(with: m.range(at: 2))
        let ordered = marker.first?.isNumber ?? false
        let number = ordered ? (Int(marker.dropLast()) ?? 0) : 0
        return ListLine(
            indent: ns.substring(with: m.range(at: 1)),
            marker: marker,
            ordered: ordered,
            number: number,
            isTask: m.range(at: 4).location != NSNotFound,
            prefixLength: m.range.length,
            content: ns.substring(from: NSMaxRange(m.range))
        )
    }

    // MARK: Key handling

    override func insertNewline(_ sender: Any?) {
        let sel = selectedRange()
        guard sel.length == 0 else { return super.insertNewline(sender) }
        let ns = string as NSString
        let content = lineContentRange(at: sel.location)
        let line = ns.substring(with: content)
        let column = sel.location - content.location

        if let item = parseList(line), column >= item.prefixLength {
            if item.content.trimmingCharacters(in: .whitespaces).isEmpty {
                replace(content, with: "")
                setSelectedRange(NSRange(location: content.location, length: 0))
            } else {
                insertText("\n" + item.nextPrefix, replacementRange: sel)
            }
            return
        }

        if let m = Rx.quote.firstMatch(in: line, range: fullRange(line)), column >= m.range.length {
            let lineNS = line as NSString
            let marker = lineNS.substring(with: m.range(at: 1))
            let rest = lineNS.substring(from: m.range.length)
            if rest.trimmingCharacters(in: .whitespaces).isEmpty {
                replace(content, with: "")
                setSelectedRange(NSRange(location: content.location, length: 0))
            } else {
                insertText("\n" + (marker.hasSuffix(" ") ? marker : marker + " "), replacementRange: sel)
            }
            return
        }
        super.insertNewline(sender)
    }

    override func insertTab(_ sender: Any?) {
        let sel = selectedRange()
        let ns = string as NSString
        let content = lineContentRange(at: sel.location)
        guard parseList(ns.substring(with: content)) != nil else { return super.insertTab(sender) }
        replace(NSRange(location: content.location, length: 0), with: "  ")
        setSelectedRange(NSRange(location: sel.location + 2, length: sel.length))
    }

    override func insertBacktab(_ sender: Any?) {
        let sel = selectedRange()
        let ns = string as NSString
        let content = lineContentRange(at: sel.location)
        let line = ns.substring(with: content)
        guard parseList(line) != nil else { return super.insertBacktab(sender) }
        var remove = 0
        for ch in line.prefix(2) { if ch == " " { remove += 1 } else { break } }
        if remove == 0, line.hasPrefix("\t") { remove = 1 }
        guard remove > 0 else { return }
        replace(NSRange(location: content.location, length: remove), with: "")
        setSelectedRange(NSRange(location: max(content.location, sel.location - remove), length: sel.length))
    }

    override func paste(_ sender: Any?) {
        let sel = selectedRange()
        if sel.length > 0,
           let raw = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           isWebURL(raw) {
            let selected = (string as NSString).substring(with: sel)
            let link = "[\(selected)](\(raw))"
            replace(sel, with: link)
            setSelectedRange(NSRange(location: sel.location + (link as NSString).length, length: 0))
            return
        }
        super.paste(sender)
    }

    private func isWebURL(_ s: String) -> Bool {
        guard !s.contains(" "), !s.contains("\n"), let url = URL(string: s),
              let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    // MARK: Mouse

    // MARK: Code block buttons

    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        setHover(mdLayout.codeBlock(at: convert(event.locationInWindow, from: nil), origin: textContainerOrigin)?.id)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        setHover(nil)
    }

    private func setHover(_ id: String?) {
        guard id != mdLayout.hoveredBlock else { return }
        mdLayout.hoveredBlock = id
        needsDisplay = true
    }

    private func pressCodeButton(at point: NSPoint) -> Bool {
        guard let hit = mdLayout.codeBlock(at: point, origin: textContainerOrigin),
              hit.id == mdLayout.hoveredBlock,
              let button = hit.buttons.first(where: { $0.rect.contains(point) }) else { return false }
        switch button.kind {
        case .copy:
            CodeRunner.copy(hit.info.code)
            mdLayout.copiedBlock = hit.id
            needsDisplay = true
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1.2))
                self?.mdLayout.copiedBlock = nil
                self?.needsDisplay = true
            }
        case .run:
            CodeRunner.run(hit.info, workingDirectory: baseURL)
        }
        return true
    }

    override func cancelOperation(_ sender: Any?) {
        let sel = selectedRange()
        if sel.length > 0 {
            setSelectedRange(NSRange(location: NSMaxRange(sel), length: 0))
        } else if isEditable {
            onExitEdit?()
        }
    }

    override func complete(_ sender: Any?) {
        cancelOperation(sender)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if pressCodeButton(at: point) { return }
        if event.clickCount == 1, let index = character(at: point), let storage = textStorage {
            let link = storage.attribute(.mdURL, at: index, effectiveRange: nil) as? String
            let plain = event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty
            if event.modifierFlags.contains(.command), let link {
                open(link)
                return
            }
            if !isEditable, plain, let link {
                // Read mode: a click opens the link, a drag still selects text.
                super.mouseDown(with: event)
                if selectedRange().length == 0 { open(link) }
                return
            }
            if event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty {
                var run = NSRange()
                if let checked = storage.attribute(.mdCheckbox, at: index, effectiveRange: &run) as? Bool, run.length >= 3 {
                    replace(NSRange(location: run.location + 1, length: 1), with: checked ? " " : "x", force: true)
                    return
                }
            }
        }
        super.mouseDown(with: event)
    }

    private func character(at point: NSPoint) -> Int? {
        guard let lm = layoutManager, let tc = textContainer, let storage = textStorage, storage.length > 0 else { return nil }
        let origin = textContainerOrigin
        let p = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
        let glyph = lm.glyphIndex(for: p, in: tc)
        guard glyph < lm.numberOfGlyphs else { return nil }
        let box = lm.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: tc)
        guard box.contains(p) else { return nil }
        let index = lm.characterIndexForGlyph(at: glyph)
        return index < storage.length ? index : nil
    }

    private func open(_ raw: String) {
        if raw.hasPrefix("#") {
            let slug = String(raw.dropFirst()).lowercased()
            if let heading = Outline.headings(in: string).first(where: { $0.slug == slug }) {
                reveal(location: heading.location)
            }
            return
        }
        if let url = URL(string: raw), let scheme = url.scheme?.lowercased(), !scheme.isEmpty {
            // A document must not launch local files or custom schemes by itself.
            if ["http", "https", "mailto"].contains(scheme) {
                NSWorkspace.shared.open(url)
            } else if url.isFileURL {
                openLocal(url)
            }
            return
        }
        if let base = baseURL {
            let path = raw.components(separatedBy: "#")[0]
            if let url = ImageStore.resolve(path, base: base) { openLocal(url) }
        }
    }

    /// Markdown and text files open, anything else is only shown in Finder.
    private func openLocal(_ url: URL) {
        let readable: Set<String> = ["md", "markdown", "mdown", "txt"]
        if readable.contains(url.pathExtension.lowercased()) {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    // MARK: Scrolling

    func reveal(location: Int) {
        let length = (string as NSString).length
        let target = min(max(0, location), length)
        setSelectedRange(NSRange(location: target, length: 0))
        window?.makeFirstResponder(self)
        Task { @MainActor [weak self] in self?.scrollLineToTop(target) }
    }

    private func scrollLineToTop(_ location: Int) {
        guard let lm = layoutManager, let storage = textStorage, storage.length > 0,
              let scroll = enclosingScrollView else { return }
        let index = min(location, storage.length - 1)
        lm.ensureLayout(forCharacterRange: NSRange(location: 0, length: index + 1))
        let glyph = lm.glyphIndexForCharacter(at: index)
        let rect = lm.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let clip = scroll.contentView
        let maxY = max(0, frame.height - clip.bounds.height)
        let y = min(max(0, rect.minY + textContainerOrigin.y - 24), maxY)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.allowsImplicitAnimation = true
            clip.animator().setBoundsOrigin(NSPoint(x: 0, y: y))
        }
        scroll.reflectScrolledClipView(clip)
    }

    // MARK: Format actions

    @objc func toggleBold(_ sender: Any?) { toggleWrap("**") }
    @objc func toggleItalic(_ sender: Any?) { toggleWrap("*") }
    @objc func toggleCode(_ sender: Any?) { toggleWrap("`") }
    @objc func toggleStrike(_ sender: Any?) { toggleWrap("~~") }

    private func toggleWrap(_ marker: String) {
        guard isEditable else { return }
        let ns = string as NSString
        let sel = selectedRange()
        let m = (marker as NSString).length

        let markerChar = marker.utf16.first ?? 0
        func char(at i: Int) -> unichar? { (i >= 0 && i < ns.length) ? ns.character(at: i) : nil }
        // For a single `*`, a neighbouring `*` means bold, so adding italic must not strip it.
        let partOfLongerRun = m == 1 && (char(at: sel.location - 2) == markerChar || char(at: NSMaxRange(sel) + 1) == markerChar)

        if sel.location >= m, NSMaxRange(sel) + m <= ns.length, !partOfLongerRun,
           ns.substring(with: NSRange(location: sel.location - m, length: m)) == marker,
           ns.substring(with: NSRange(location: NSMaxRange(sel), length: m)) == marker {
            let outer = NSRange(location: sel.location - m, length: sel.length + 2 * m)
            replace(outer, with: ns.substring(with: sel))
            setSelectedRange(NSRange(location: outer.location, length: sel.length))
            return
        }

        if sel.length >= 2 * m {
            let inner = ns.substring(with: sel)
            let doubled = m == 1 && (inner.hasPrefix(marker + marker) || inner.hasSuffix(marker + marker))
            if !doubled, inner.hasPrefix(marker), inner.hasSuffix(marker) {
                let stripped = String(inner.dropFirst(marker.count).dropLast(marker.count))
                replace(sel, with: stripped)
                setSelectedRange(NSRange(location: sel.location, length: (stripped as NSString).length))
                return
            }
        }

        let inner = ns.substring(with: sel)
        replace(sel, with: marker + inner + marker)
        setSelectedRange(NSRange(location: sel.location + m, length: sel.length))
    }

    @objc func insertLink(_ sender: Any?) {
        let ns = string as NSString
        let sel = selectedRange()
        var url = "url"
        if let raw = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           isWebURL(raw) {
            url = raw
        }
        let label = sel.length > 0 ? ns.substring(with: sel) : "text"
        let labelLength = (label as NSString).length
        replace(sel, with: "[\(label)](\(url))")
        if sel.length > 0 {
            setSelectedRange(NSRange(location: sel.location + 1 + labelLength + 2, length: (url as NSString).length))
        } else {
            setSelectedRange(NSRange(location: sel.location + 1, length: labelLength))
        }
    }

    @objc func heading0(_ sender: Any?) { setHeading(0) }
    @objc func heading1(_ sender: Any?) { setHeading(1) }
    @objc func heading2(_ sender: Any?) { setHeading(2) }
    @objc func heading3(_ sender: Any?) { setHeading(3) }
    @objc func heading4(_ sender: Any?) { setHeading(4) }
    @objc func heading5(_ sender: Any?) { setHeading(5) }
    @objc func heading6(_ sender: Any?) { setHeading(6) }

    private func setHeading(_ level: Int) {
        let ns = string as NSString
        let content = lineContentRange(at: selectedRange().location)
        let line = ns.substring(with: content)

        var current = 0
        for ch in line { if ch == "#" { current += 1 } else { break } }
        let rest = line.dropFirst(current)
        let hasHeading = (1...6).contains(current) && (rest.isEmpty || rest.first == " " || rest.first == "\t")
        let stripped = hasHeading ? String(rest.drop(while: { $0 == " " || $0 == "\t" })) : line
        let target = (hasHeading && current == level) ? 0 : level
        let result = (target > 0 ? String(repeating: "#", count: target) + " " : "") + stripped

        replace(content, with: result)
        setSelectedRange(NSRange(location: content.location + (result as NSString).length, length: 0))
    }

    @objc func toggleBulletList(_ sender: Any?) {
        toggleLines(
            add: "- ",
            detect: Rx.make(#"^([ \t]*)([-*+][ \t]+)"#),
            stripBeforeAdd: Rx.make(#"^([ \t]*)((?:[-*+][ \t]+)?\[[ xX]\][ \t]+)"#)
        )
    }

    @objc func toggleTaskList(_ sender: Any?) {
        toggleLines(
            add: "- [ ] ",
            detect: Rx.make(#"^([ \t]*)([-*+][ \t]+\[[ xX]\][ \t]+)"#),
            stripBeforeAdd: Rx.make(#"^([ \t]*)([-*+][ \t]+)"#)
        )
    }

    @objc func toggleQuote(_ sender: Any?) {
        toggleLines(add: "> ", detect: Rx.make(#"^([ \t]*)(>[ \t]?)"#), stripBeforeAdd: nil)
    }

    /// Adds `prefix` to every non-empty selected line, or removes it when all of them already have it.
    private func toggleLines(add prefix: String, detect: NSRegularExpression, stripBeforeAdd: NSRegularExpression?) {
        let ns = string as NSString
        let lineRange = ns.lineRange(for: selectedRange())
        var body = ns.substring(with: lineRange)
        while let last = body.last, last.isNewline { body.removeLast() }
        let replaceRange = NSRange(location: lineRange.location, length: (body as NSString).length)

        func match(_ rx: NSRegularExpression, _ line: String) -> NSTextCheckingResult? {
            rx.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))
        }
        func isBlank(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces).isEmpty }

        let lines = body.components(separatedBy: "\n")
        let filled = lines.filter { !isBlank($0) }
        let removing = !filled.isEmpty && filled.allSatisfy { match(detect, $0) != nil }

        let output = lines.map { original -> String in
            if isBlank(original) { return original }
            var line = original
            if removing {
                if let m = match(detect, line) {
                    line = (line as NSString).replacingCharacters(in: m.range(at: 2), with: "")
                }
                return line
            }
            if let strip = stripBeforeAdd, let m = match(strip, line) {
                line = (line as NSString).replacingCharacters(in: m.range(at: 2), with: "")
            }
            let indent = line.prefix(while: { $0 == " " || $0 == "\t" })
            return String(indent) + prefix + line.dropFirst(indent.count)
        }

        let joined = output.joined(separator: "\n")
        replace(replaceRange, with: joined)
        setSelectedRange(NSRange(location: replaceRange.location, length: (joined as NSString).length))
    }
}
