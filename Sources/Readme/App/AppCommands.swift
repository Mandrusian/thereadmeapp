import SwiftUI
import AppKit

@MainActor
private func send(_ selector: Selector) {
    NSApp.sendAction(selector, to: nil, from: nil)
}

struct AppCommands: Commands {
    @AppStorage("fontSize") private var fontSize = 17.0
    @AppStorage("viewMode") private var mode: ViewMode = .read
    @AppStorage("showOutline") private var showOutline = false

    var body: some Commands {
        CommandMenu("Format") {
            Button("Bold") { send(#selector(MarkdownTextView.toggleBold(_:))) }
                .keyboardShortcut("b")
            Button("Italic") { send(#selector(MarkdownTextView.toggleItalic(_:))) }
                .keyboardShortcut("i")
            Button("Code") { send(#selector(MarkdownTextView.toggleCode(_:))) }
                .keyboardShortcut("m", modifiers: [.command, .shift])
            Button("Strikethrough") { send(#selector(MarkdownTextView.toggleStrike(_:))) }
                .keyboardShortcut("x", modifiers: [.command, .shift])
            Button("Link") { send(#selector(MarkdownTextView.insertLink(_:))) }
                .keyboardShortcut("k")

            Divider()

            Button("Heading 1") { send(#selector(MarkdownTextView.heading1(_:))) }
                .keyboardShortcut("1")
            Button("Heading 2") { send(#selector(MarkdownTextView.heading2(_:))) }
                .keyboardShortcut("2")
            Button("Heading 3") { send(#selector(MarkdownTextView.heading3(_:))) }
                .keyboardShortcut("3")
            Button("Heading 4") { send(#selector(MarkdownTextView.heading4(_:))) }
                .keyboardShortcut("4")
            Button("Heading 5") { send(#selector(MarkdownTextView.heading5(_:))) }
                .keyboardShortcut("5")
            Button("Heading 6") { send(#selector(MarkdownTextView.heading6(_:))) }
                .keyboardShortcut("6")
            Button("Body Text") { send(#selector(MarkdownTextView.heading0(_:))) }
                .keyboardShortcut("0", modifiers: [.command, .option])

            Divider()

            Button("Bulleted List") { send(#selector(MarkdownTextView.toggleBulletList(_:))) }
                .keyboardShortcut("l", modifiers: [.command, .shift])
            Button("Task List") { send(#selector(MarkdownTextView.toggleTaskList(_:))) }
                .keyboardShortcut("l", modifiers: [.command, .option])
            Button("Quote") { send(#selector(MarkdownTextView.toggleQuote(_:))) }
                .keyboardShortcut("'")
        }

        CommandGroup(after: .toolbar) {
            Divider()
            Button(mode == .edit ? "Stop Editing" : "Edit") { mode = mode == .edit ? .read : .edit }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            Button(mode == .source ? "Show Rendered" : "Show Source") { mode = mode == .source ? .edit : .source }
                .keyboardShortcut("/")
            Button(showOutline ? "Hide Outline" : "Show Outline") { showOutline.toggle() }
                .keyboardShortcut("o", modifiers: [.command, .option])
            Divider()
            Button("Zoom In") { fontSize = min(fontSize + 1, 32) }
                .keyboardShortcut("=")
            Button("Zoom Out") { fontSize = max(fontSize - 1, 11) }
                .keyboardShortcut("-")
            Button("Actual Size") { fontSize = 17 }
                .keyboardShortcut("0")
        }
    }
}
