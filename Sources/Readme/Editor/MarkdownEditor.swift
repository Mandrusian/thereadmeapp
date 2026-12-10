import SwiftUI
import AppKit

struct JumpRequest: Equatable {
    let id = UUID()
    let location: Int
}

struct MarkdownEditor: NSViewRepresentable {
    @Binding var text: String
    var theme: Theme
    var baseURL: URL?
    var jump: JumpRequest?
    var editable: Bool
    var onExitEdit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = MarkdownTextView.make()
        textView.delegate = context.coordinator
        textView.isEditable = editable
        textView.isSelectable = true
        textView.onExitEdit = { [weak coordinator = context.coordinator] in coordinator?.parent.onExitEdit() }

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.documentView = textView

        context.coordinator.attach(textView)
        textView.string = text
        context.coordinator.restyle(force: true)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let c = context.coordinator
        c.parent = self
        guard let textView = c.textView else { return }

        if textView.string != text {
            let selection = textView.selectedRange()
            let length = (text as NSString).length
            c.isApplying = true
            textView.string = text
            textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
            c.isApplying = false
            c.restyle(force: true)
        } else if textView.isEditable != editable {
            textView.isEditable = editable
            c.restyle(force: true)
        } else if c.appliedTheme != theme || c.appliedBase != baseURL {
            c.restyle(force: true)
        }

        if let jump, jump.id != c.lastJump {
            c.lastJump = jump.id
            textView.reveal(location: jump.location)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownEditor
        weak var textView: MarkdownTextView?
        let images: ImageStore
        let styler: MarkdownStyler

        var appliedTheme: Theme?
        var appliedBase: URL?
        var lastActive = NSRange(location: -1, length: 0)
        var lastJump: UUID?
        var isApplying = false
        private var pendingGeometry = false
        private var geometryTask: Task<Void, Never>?

        init(_ parent: MarkdownEditor) {
            let store = ImageStore()
            self.parent = parent
            self.images = store
            self.styler = MarkdownStyler(theme: parent.theme, images: store)
        }

        func attach(_ textView: MarkdownTextView) {
            self.textView = textView
            textView.mdLayout.images = images
            images.onChange = { [weak self] in self?.restyle(force: true) }
            textView.onGeometryChange = { [weak self] in
                guard let self else { return }
                // Width only matters for image rows, so skip the full restyle otherwise and debounce it.
                guard self.styler.hasImageLines else { return }
                self.geometryTask?.cancel()
                self.geometryTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(150))
                    guard !Task.isCancelled else { return }
                    self?.restyle(force: true)
                }
            }
        }

        func restyle(force: Bool = false) {
            guard !isApplying else { return }
            performRestyle(force: force)
            if pendingGeometry {
                pendingGeometry = false
                performRestyle(force: true)
            }
        }

        private func performRestyle(force: Bool) {
            guard let tv = textView, let storage = tv.textStorage, let container = tv.textContainer else { return }
            if tv.hasMarkedText() { return }

            let ns = storage.string as NSString
            var selection = tv.selectedRange()
            selection.location = min(selection.location, ns.length)
            selection.length = min(selection.length, ns.length - selection.location)
            let active = ns.lineRange(for: selection)
            let theme = parent.theme

            if !force, !tv.isEditable { return }
            if !force, active == lastActive, appliedTheme == theme { return }

            isApplying = true
            defer { isApplying = false }

            tv.maxReadingWidth = theme.size * (theme.source ? 54 : 42)
            tv.baseURL = parent.baseURL
            styler.theme = theme
            styler.revealsCaretLine = tv.isEditable
            styler.baseURL = parent.baseURL
            let usable = tv.bounds.width - 2 * tv.textContainerInset.width - 2 * container.lineFragmentPadding
            styler.availableWidth = max(100, usable)

            styler.style(storage, selection: selection)
            tv.typingAttributes = styler.bodyAttributes
            tv.insertionPointColor = Palette.accent
            tv.selectedTextAttributes = [.backgroundColor: Palette.accent.withAlphaComponent(0.25)]
            tv.needsDisplay = true

            lastActive = active
            appliedTheme = theme
            appliedBase = parent.baseURL
        }

        // MARK: NSTextViewDelegate

        func textDidChange(_ notification: Notification) {
            guard !isApplying, let tv = textView else { return }
            parent.text = tv.string
            restyle(force: true)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isApplying else { return }
            restyle()
        }
    }
}
