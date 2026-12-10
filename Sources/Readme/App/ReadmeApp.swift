import SwiftUI

@main
struct ReadmeApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { file in
            DocumentView(document: file.$document, fileURL: file.fileURL)
        }
        .defaultSize(width: 880, height: 780)
        .commands { AppCommands() }

        Settings { SettingsView() }
    }
}
