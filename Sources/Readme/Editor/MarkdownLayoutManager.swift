@preconcurrency import AppKit

/// Draws the parts of the rendered view that plain text attributes cannot:
/// code boxes, quote bars, rules, bullets, checkboxes and images.
final class MarkdownLayoutManager: NSLayoutManager {
    @MainActor var images: ImageStore?
    @MainActor var hoveredBlock: String?
    @MainActor var copiedBlock: String?

    struct CodeButton {
        enum Kind { case copy, run }
        let kind: Kind
        let rect: NSRect
    }

    struct CodeBlockLayout {
        let id: String
        let info: CodeInfo
        let buttons: [CodeButton]
    }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        // Boxes go under the selection and background colours, everything else on top of them.
        MainActor.assumeIsolated { renderBlocks(glyphsToShow, origin: origin) }
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        MainActor.assumeIsolated { renderOverlays(glyphsToShow, origin: origin) }
    }

    /// Selection and inline code backgrounds: rounded, with a little air between lines.
    override func fillBackgroundRectArray(_ rectArray: UnsafePointer<NSRect>, count rectCount: Int, forCharacterRange charRange: NSRange, color: NSColor) {
        color.setFill()
        for index in 0..<rectCount {
            let rect = rectArray[index].insetBy(dx: 0, dy: 1.5)
            NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
        }
    }

    @MainActor
    private func blockRuns(_ glyphsToShow: NSRange, storage: NSTextStorage) -> [(id: String, range: NSRange)] {
        let whole = NSRange(location: 0, length: storage.length)
        let chars = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        var seen = Set<String>()
        var result: [(id: String, range: NSRange)] = []
        for (value, range) in runs(.mdBlock, in: chars, storage: storage) {
            guard let id = value as? String else { continue }
            var full = NSRange()
            _ = storage.attribute(.mdBlock, at: range.location, longestEffectiveRange: &full, in: whole)
            if seen.insert(id).inserted { result.append((id, full)) }
        }
        return result
    }

    @MainActor
    private func renderBlocks(_ glyphsToShow: NSRange, origin: NSPoint) {
        guard let storage = textStorage, let container = textContainers.first, storage.length > 0 else { return }
        for block in blockRuns(glyphsToShow, storage: storage) {
            guard let rect = blockRect(for: block.range, origin: origin, container: container) else { continue }
            drawBlock(id: block.id, rect: rect)
        }
    }

    @MainActor
    private func renderOverlays(_ glyphsToShow: NSRange, origin: NSPoint) {
        guard let storage = textStorage, let container = textContainers.first, storage.length > 0 else { return }
        let chars = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)

        for block in blockRuns(glyphsToShow, storage: storage) where block.id.hasPrefix("code") {
            guard block.id == hoveredBlock || block.id == copiedBlock,
                  let info = storage.attribute(.mdCode, at: block.range.location, effectiveRange: nil) as? CodeInfo,
                  let rect = blockRect(for: block.range, origin: origin, container: container) else { continue }
            drawButtons(buttons(for: rect.insetBy(dx: 0, dy: -8), info: info), copied: block.id == copiedBlock)
        }

        for (_, range) in runs(.mdBullet, in: chars, storage: storage) {
            for index in range.location..<NSMaxRange(range) {
                drawBullet(at: index, storage: storage, origin: origin, container: container)
            }
        }

        for (value, range) in runs(.mdCheckbox, in: chars, storage: storage) {
            guard let checked = value as? Bool else { continue }
            drawCheckbox(range: range, checked: checked, storage: storage, origin: origin, container: container)
        }

        for (value, range) in runs(.mdImages, in: chars, storage: storage) {
            guard let line = value as? ImageLine else { continue }
            drawImages(line, range: range, origin: origin, container: container)
        }
    }

    @MainActor private func runs(_ key: NSAttributedString.Key, in range: NSRange, storage: NSTextStorage) -> [(Any, NSRange)] {
        var out: [(Any, NSRange)] = []
        storage.enumerateAttribute(key, in: range, options: []) { value, r, _ in
            if let value { out.append((value, r)) }
        }
        return out
    }

    // MARK: Code buttons

    @MainActor
    private static let buttonFont = NSFont.systemFont(ofSize: 11, weight: .medium)

    @MainActor
    private func buttons(for box: NSRect, info: CodeInfo) -> [CodeButton] {
        var items: [(CodeButton.Kind, String)] = [(.copy, "Copied")]
        if info.language != nil { items.append((.run, "Run")) }
        var x = box.maxX - 10
        var result: [CodeButton] = []
        for (kind, label) in items {
            let width = ceil(label.size(withAttributes: [.font: Self.buttonFont]).width) + 16
            x -= width
            result.append(CodeButton(kind: kind, rect: NSRect(x: x, y: box.minY + 8, width: width, height: 22)))
            x -= 6
        }
        return result
    }

    @MainActor
    private func drawButtons(_ buttons: [CodeButton], copied: Bool) {
        for button in buttons {
            let isCopy = button.kind == .copy
            let label = isCopy ? (copied ? "Copied" : "Copy") : "Run"
            let path = NSBezierPath(roundedRect: button.rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
            Palette.background.setFill()
            path.fill()
            Palette.rule.setStroke()
            path.lineWidth = 1
            path.stroke()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: Self.buttonFont,
                .foregroundColor: (isCopy && copied) ? Palette.accent : Palette.secondary
            ]
            let size = label.size(withAttributes: attributes)
            label.draw(at: NSPoint(x: button.rect.midX - size.width / 2, y: button.rect.midY - size.height / 2), withAttributes: attributes)
        }
    }

    /// The code block under a point in view coordinates, if any, with its button frames.
    @MainActor
    func codeBlock(at point: NSPoint, origin: NSPoint) -> CodeBlockLayout? {
        guard let storage = textStorage, let container = textContainers.first, storage.length > 0, numberOfGlyphs > 0 else { return nil }
        let local = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
        guard local.x >= -4, local.x <= container.size.width + 4 else { return nil }
        let glyph = glyphIndex(for: local, in: container)
        guard glyph < numberOfGlyphs else { return nil }
        let index = characterIndexForGlyph(at: glyph)
        guard index < storage.length,
              let info = storage.attribute(.mdCode, at: index, effectiveRange: nil) as? CodeInfo,
              let id = storage.attribute(.mdBlock, at: index, effectiveRange: nil) as? String else { return nil }
        var full = NSRange()
        _ = storage.attribute(.mdBlock, at: index, longestEffectiveRange: &full, in: NSRange(location: 0, length: storage.length))
        guard let rect = blockRect(for: full, origin: origin, container: container) else { return nil }
        let box = rect.insetBy(dx: 0, dy: -8)
        guard box.contains(point) else { return nil }
        return CodeBlockLayout(id: id, info: info, buttons: buttons(for: box, info: info))
    }

    // MARK: Blocks

    @MainActor private func blockRect(for characters: NSRange, origin: NSPoint, container: NSTextContainer) -> NSRect? {
        let glyphs = glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
        var rect = NSRect.null
        enumerateLineFragments(forGlyphRange: glyphs) { _, used, _, _, _ in
            rect = rect.union(used)
        }
        guard !rect.isNull else { return nil }
        return NSRect(x: origin.x, y: origin.y + rect.minY, width: container.size.width, height: rect.height)
    }

    @MainActor private func drawBlock(id: String, rect: NSRect) {
        let kind = id.prefix(while: { $0 != "#" })
        switch kind {
        case "code", "table":
            Palette.codeBackground.setFill()
            let box = rect.insetBy(dx: 0, dy: -8)
            NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
        case "quote":
            Palette.quoteBar.setFill()
            let bar = NSRect(x: rect.minX, y: rect.minY + 1, width: 3, height: max(2, rect.height - 2))
            NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5).fill()
        case "rule":
            drawHairline(y: rect.midY, rect: rect)
        case "under":
            drawHairline(y: rect.maxY + 6, rect: rect)
        default:
            break
        }
    }

    @MainActor private func drawHairline(y: CGFloat, rect: NSRect) {
        Palette.rule.setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1
        let snapped = y.rounded() + 0.5
        path.move(to: NSPoint(x: rect.minX, y: snapped))
        path.line(to: NSPoint(x: rect.maxX, y: snapped))
        path.stroke()
    }

    // MARK: Bullets and checkboxes

    private struct GlyphMetrics {
        let box: NSRect
        let baseline: CGFloat
        let font: NSFont
    }

    @MainActor private func metrics(at index: Int, storage: NSTextStorage, origin: NSPoint, container: NSTextContainer) -> GlyphMetrics? {
        guard index < storage.length else { return nil }
        let glyph = glyphIndexForCharacter(at: index)
        let fragment = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let location = self.location(forGlyphAt: glyph)
        let box = boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        let font = storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont ?? .systemFont(ofSize: 15)
        return GlyphMetrics(
            box: box.offsetBy(dx: origin.x, dy: origin.y),
            baseline: origin.y + fragment.minY + location.y,
            font: font
        )
    }

    @MainActor private func drawBullet(at index: Int, storage: NSTextStorage, origin: NSPoint, container: NSTextContainer) {
        guard let m = metrics(at: index, storage: storage, origin: origin, container: container) else { return }
        let diameter = max(4, m.font.pointSize * 0.27)
        let center = NSPoint(x: m.box.minX + diameter * 0.9, y: m.baseline - m.font.xHeight * 0.52)
        Palette.accent.setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)).fill()
    }

    @MainActor private func drawCheckbox(range: NSRange, checked: Bool, storage: NSTextStorage, origin: NSPoint, container: NSTextContainer) {
        guard let first = metrics(at: range.location, storage: storage, origin: origin, container: container) else { return }
        let side = first.font.pointSize * 0.8
        let rect = NSRect(
            x: first.box.minX + 1,
            y: first.baseline - first.font.capHeight * 0.5 - side / 2,
            width: side,
            height: side
        )
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), xRadius: 4, yRadius: 4)
        if checked {
            Palette.accent.setFill()
            path.fill()
            let tick = NSBezierPath()
            tick.lineWidth = 1.8
            tick.lineCapStyle = .round
            tick.lineJoinStyle = .round
            tick.move(to: NSPoint(x: rect.minX + side * 0.26, y: rect.minY + side * 0.52))
            tick.line(to: NSPoint(x: rect.minX + side * 0.43, y: rect.minY + side * 0.69))
            tick.line(to: NSPoint(x: rect.minX + side * 0.76, y: rect.minY + side * 0.31))
            NSColor.white.setStroke()
            tick.stroke()
        } else {
            path.lineWidth = 1.5
            Palette.marker.setStroke()
            path.stroke()
        }
    }

    // MARK: Images

    @MainActor private func drawImages(_ line: ImageLine, range: NSRange, origin: NSPoint, container: NSTextContainer) {
        guard let images else { return }
        let glyph = glyphIndexForCharacter(at: range.location)
        let fragment = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let padding = container.lineFragmentPadding
        let available = container.size.width - padding * 2
        let items = ImageLayout.items(for: line, store: images, available: available)
        guard !items.isEmpty else { return }

        let total = items.reduce(0) { $0 + $1.size.width } + ImageLayout.gap * CGFloat(items.count - 1)
        var x = origin.x + padding + (line.centered ? max(0, (available - total) / 2) : 0)
        let rowHeight = ImageLayout.rowHeight(items)
        let top = origin.y + fragment.minY + 6

        for item in items {
            let y = top + (rowHeight - item.size.height) / 2
            let rect = NSRect(x: x, y: y, width: item.size.width, height: item.size.height)
            let radius: CGFloat = item.size.height > 60 ? 8 : 3
            let clip = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
            if let image = item.image {
                NSGraphicsContext.saveGraphicsState()
                clip.addClip()
                image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                NSGraphicsContext.restoreGraphicsState()
            } else {
                Palette.codeBackground.setFill()
                clip.fill()
            }
            x += item.size.width + ImageLayout.gap
        }
    }
}
