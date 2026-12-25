import SwiftUI

// Liquid Glass needs macOS 26. Earlier versions get the closest standard material.

extension View {
    /// For the controls that float above the content, not for the content itself.
    @ViewBuilder
    func glassCapsule() -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: .capsule)
        } else {
            background(.regularMaterial, in: .capsule)
                .overlay(Capsule().strokeBorder(.separator))
        }
    }

    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }

    /// The desktop shows through, with a hint of the icon's colors for the glass to pick up.
    func translucentWindow() -> some View {
        background {
            ZStack {
                WindowMaterial()
                // Keeps text readable over any desktop.
                Color(nsColor: .windowBackgroundColor).opacity(0.45)
                LinearGradient(colors: [.pink.opacity(0.14), .purple.opacity(0.09), .blue.opacity(0.07)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .ignoresSafeArea()
        }
    }
}

private struct WindowMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
