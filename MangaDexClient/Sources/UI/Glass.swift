import SwiftUI

extension View {
    @ViewBuilder
    func glassCard(in shape: some Shape = RoundedRectangle(cornerRadius: 12)) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.background(.regularMaterial, in: shape)
        }
    }
}
