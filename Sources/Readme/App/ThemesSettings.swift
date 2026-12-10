import SwiftUI
import UniformTypeIdentifiers

struct ThemesSettings: View {
    @State private var store = ThemeStore.shared
    @State private var importing = false
    @State private var importError: String?
    @State private var copied = false

    var body: some View {
        Form {
            Section("Themes") {
                ThemeRow(name: "Readme", appearance: "System", swatch: nil, selected: store.activeID.isEmpty) { store.activeID = "" }
                ForEach(store.themes) { theme in
                    ThemeRow(name: theme.name, appearance: theme.isDark ? "Dark" : "Light", swatch: theme, selected: store.activeID == theme.id) {
                        store.activeID = theme.id
                    } onDelete: {
                        store.remove(theme)
                    }
                }
            }

            Section {
                HStack {
                    Button("Import Theme…") { importing = true }
                    Button(copied ? "Copied" : "Copy AI Guide") { copyGuide() }
                    Button("Show Folder") { NSWorkspace.shared.open(store.folder) }
                    Spacer()
                }
            } footer: {
                Text("To make a theme, copy the AI guide, paste it into any AI chat and describe the look you want. Save its reply as a .json file and import it here.")
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do { try store.importTheme(at: url) } catch { importError = error.localizedDescription }
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
        .alert("Could not import the theme", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
    }

    private func copyGuide() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ThemeGuide.markdown, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            copied = false
        }
    }
}

private struct ThemeRow: View {
    let name: String
    let appearance: String
    let swatch: CustomTheme?
    let selected: Bool
    var onSelect: () -> Void
    var onDelete: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onSelect) {
                HStack(spacing: 10) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Color.accentColor : .secondary)
                    VStack(alignment: .leading) {
                        Text(name)
                        Text(appearance).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let swatch { Swatches(theme: swatch) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if let onDelete {
                Button("Delete \(name)", systemImage: "trash", action: onDelete)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct Swatches: View {
    let theme: CustomTheme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(["background", "text", "accent", "keyword", "string"], id: \.self) { key in
                Circle()
                    .fill(Color(nsColor: theme.color(key)))
                    .frame(width: 14, height: 14)
                    .overlay(Circle().strokeBorder(.secondary.opacity(0.4), lineWidth: 0.5))
            }
        }
        .accessibilityHidden(true)
    }
}
