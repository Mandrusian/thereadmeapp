import SwiftUI

struct DocumentView: View {
    @Binding var document: MarkdownDocument
    let fileURL: URL?

    @AppStorage("fontFamily") private var family: ReadingFont = .sans
    @AppStorage("fontSize") private var size = 17.0
    @AppStorage("showOutline") private var showOutline = false
    @AppStorage("viewMode") private var mode: ViewMode = .read
    @AppStorage(Pref.appearance) private var appearance: AppearanceMode = .system
    @AppStorage(Pref.translucent) private var translucent = false
    @AppStorage(Pref.liquidGlass) private var liquidGlass = false
    @AppStorage(Pref.prism) private var prism = false
    private let themes = ThemeStore.shared

    @State private var jump: JumpRequest?

    private var theme: Theme {
        Theme(family: themes.active?.fontFamily ?? family, size: CGFloat(size), source: mode == .source, paletteID: themes.activeID)
    }

    private var usesPrism: Bool { prism || themes.active?.prism == true }

    private var scheme: ColorScheme? {
        if usesPrism { return .dark }
        if let custom = themes.active { return custom.isDark ? .dark : .light }
        return appearance.colorScheme
    }

    var body: some View {
        VStack(spacing: 0) {
            MarkdownEditor(text: $document.text, theme: theme, baseURL: fileURL, jump: jump,
                           editable: mode.isEditable, onExitEdit: { mode = .read })
            if !liquidGlass { StatusBar(text: document.text) }
        }
        .overlay(alignment: .bottomTrailing) {
            if liquidGlass {
                StatusBar(text: document.text, floating: true)
                    .padding(.horizontal, 8)
                    .glassCapsule(true)
                    .padding(14)
            }
        }
        .background(Backdrop())
        .background(WindowAccessor { window in
            window.isOpaque = !translucent
            window.backgroundColor = translucent ? .clear : .windowBackgroundColor
        })
        .toolbarBackground(.hidden, for: .windowToolbar)   // the title bar takes the backdrop in every theme
        .preferredColorScheme(scheme)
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
    var floating = false

    var body: some View {
        let words = text.split(whereSeparator: \.isWhitespace).count
        let minutes = max(1, Int((Double(words) / 220).rounded(.up)))

        HStack(spacing: 12) {
            if !floating { Spacer() }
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
        .padding(.horizontal, floating ? 10 : 16)
        .frame(height: floating ? 30 : 24)
    }
}
