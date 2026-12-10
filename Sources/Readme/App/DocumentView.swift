import SwiftUI

struct DocumentView: View {
    @Binding var document: MarkdownDocument
    let fileURL: URL?

    @AppStorage("fontFamily") private var family: ReadingFont = .sans
    @AppStorage("fontSize") private var size = 17.0
    @AppStorage("showOutline") private var showOutline = false
    @AppStorage("viewMode") private var mode: ViewMode = .read

    @State private var jump: JumpRequest?

    private var theme: Theme {
        Theme(family: family, size: CGFloat(size), source: mode == .source)
    }

    var body: some View {
        VStack(spacing: 0) {
            MarkdownEditor(text: $document.text, theme: theme, baseURL: fileURL, jump: jump,
                           editable: mode.isEditable, onExitEdit: { mode = .read })
            StatusBar(text: document.text)
        }
        .background(Color(nsColor: Palette.background))
        .inspector(isPresented: $showOutline) {
            OutlineView(text: document.text) { heading in
                jump = JumpRequest(location: heading.location)
            }
            .inspectorColumnWidth(min: 180, ideal: 220, max: 320)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Picker("Mode", selection: $mode) {
                    ForEach(ViewMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .help("Read, edit or show source. Escape leaves edit mode.")

                Menu {
                    Picker("Font", selection: $family) {
                        ForEach(ReadingFont.allCases) { font in
                            Text(font.title).tag(font)
                        }
                    }
                    .pickerStyle(.inline)
                    Divider()
                    Button("Larger") { size = min(size + 1, 32) }
                    Button("Smaller") { size = max(size - 1, 11) }
                    Button("Actual Size") { size = 17 }
                } label: {
                    Label("Text", systemImage: "textformat.size")
                }
                .help("Font and size")

                Toggle(isOn: $showOutline) {
                    Label("Outline", systemImage: "list.bullet.indent")
                }
                .help("Show or hide the outline")
            }
        }
        .frame(minWidth: 480, minHeight: 360)
    }
}

private struct StatusBar: View {
    let text: String

    var body: some View {
        let words = text.split(whereSeparator: \.isWhitespace).count
        let minutes = max(1, Int((Double(words) / 220).rounded(.up)))

        HStack(spacing: 12) {
            Spacer()
            if words == 0 {
                Text("Empty")
            } else {
                Text("\(words) words")
                Text("\(minutes) min read")
            }
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .frame(height: 24)
    }
}
