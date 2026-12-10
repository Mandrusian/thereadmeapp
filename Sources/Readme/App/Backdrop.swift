import SwiftUI

/// Everything behind the text: solid, translucent, or amoled black with prism light.
struct Backdrop: View {
    @AppStorage(Pref.translucent) private var translucent = false
    @AppStorage(Pref.translucency) private var translucency = 0.35
    @AppStorage(Pref.prism) private var prism = false
    @AppStorage(Pref.prismTracking) private var tracking = true
    @AppStorage(Pref.prismIntensity) private var intensity = 0.8
    @AppStorage(Pref.prismDim) private var dim = 0.45
    private let themes = ThemeStore.shared

    private var usesPrism: Bool { prism || themes.active?.prism == true }

    var body: some View {
        ZStack {
            if translucent { VisualEffectView() }
            base.opacity(translucent ? 1 - translucency : 1)
            if usesPrism {
                PrismView(tracking: tracking, intensity: intensity)
                Color.black.opacity(dim)   // over the light, under the text
            }
        }
        .ignoresSafeArea()
    }

    private var base: Color {
        usesPrism && themes.active == nil ? .black : Color(nsColor: Palette.background)
    }
}
