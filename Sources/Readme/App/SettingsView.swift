import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettings() }
            Tab("Appearance", systemImage: "paintpalette") { AppearanceSettings() }
            Tab("Themes", systemImage: "swatchpalette") { ThemesSettings() }
        }
        .frame(width: 460)
        .scenePadding()
    }
}

private struct GeneralSettings: View {
    @AppStorage("fontFamily") private var family: ReadingFont = .sans
    @AppStorage("fontSize") private var size = 17.0
    @AppStorage("viewMode") private var mode: ViewMode = .read

    var body: some View {
        Form {
            Picker("Font", selection: $family) {
                ForEach(ReadingFont.allCases) { Text($0.title).tag($0) }
            }
            Stepper("Text size: \(Int(size)) pt", value: $size, in: 11...32)
            Picker("Open files in", selection: $mode) {
                ForEach(ViewMode.allCases) { Text($0.title).tag($0) }
            }
        }
        .formStyle(.grouped)
    }
}

private struct AppearanceSettings: View {
    @AppStorage(Pref.appearance) private var appearance: AppearanceMode = .system
    @AppStorage(Pref.translucent) private var translucent = false
    @AppStorage(Pref.translucency) private var translucency = 0.35
    @AppStorage(Pref.liquidGlass) private var liquidGlass = false
    @AppStorage(Pref.prism) private var prism = false
    @AppStorage(Pref.prismTracking) private var tracking = true
    @AppStorage(Pref.prismIntensity) private var intensity = 0.8
    @AppStorage(Pref.prismDim) private var dim = 0.45

    var body: some View {
        Form {
            Section {
                Picker("Theme", selection: $appearance) {
                    ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                }
                .disabled(prism || ThemeStore.shared.active != nil)
                if ThemeStore.shared.active != nil {
                    Text("The imported theme sets this.").font(.caption).foregroundStyle(.secondary)
                } else if prism {
                    Text("Prism styling is always dark.").font(.caption).foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle("Translucency", isOn: $translucent)
                Slider(value: $translucency, in: 0.1...0.9) { Text("Amount") }
                    .disabled(!translucent)
            } footer: {
                Text("Lets the desktop show through the window.")
            }

            Section {
                Toggle("Liquid Glass", isOn: $liquidGlass)
            } footer: {
                Text("Floats the word count in a glass capsule. Uses the system Liquid Glass on macOS 26 or newer, a blurred material before that.")
            }

            Section {
                Toggle("Prism styling", isOn: $prism)
                Toggle("Follow the mouse", isOn: $tracking)
                    .disabled(!prism)
                Slider(value: $intensity, in: 0.2...1) { Text("Intensity") }
                    .disabled(!prism)
                Slider(value: $dim, in: 0...0.85) { Text("Dim behind text") }
                    .disabled(!prism)
            } footer: {
                Text("The website's prism on pure black. The beam tilts and the facets turn with your pointer.")
            }
        }
        .formStyle(.grouped)
    }
}
