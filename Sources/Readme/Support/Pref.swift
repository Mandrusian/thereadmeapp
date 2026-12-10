import SwiftUI

/// UserDefaults keys shared by the settings window and the document windows.
enum Pref {
    static let appearance = "appearance"
    static let translucent = "translucent"
    static let translucency = "translucency"
    static let liquidGlass = "liquidGlass"
    static let prism = "prism"
    static let prismTracking = "prismTracking"
    static let prismIntensity = "prismIntensity"
    static let prismDim = "prismDim"
    static let theme = "theme"
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
