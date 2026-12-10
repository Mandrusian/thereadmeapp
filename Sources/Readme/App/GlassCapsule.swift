import SwiftUI

extension View {
    /// Liquid Glass on macOS 26 and newer, a blurred material before that.
    @ViewBuilder
    func glassCapsule(_ enabled: Bool) -> some View {
        if !enabled {
            self
        } else if #available(macOS 26, *) {
            self.glassEffect(.regular, in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
    }
}
