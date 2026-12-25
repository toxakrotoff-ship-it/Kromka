import AppKit
import SwiftUI

private struct Glass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct Surface: View {
    let style: PanelStyle
    let fx: Effects
    let board: Board
    let hour: Int
    let artwork: Artwork?
    private var colors: [Color] { board.theme(fx.theme, hour: hour).colors }
    private var shade: Double {
        switch style.glass {
        case .light: return 0.29
        case .regular: return 0.46
        case .dense: return 0.84
        }
    }
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var shape: RoundedRectangle { RoundedRectangle(cornerRadius: fx.radius, style: .continuous) }
    var body: some View {
        ZStack {
            if opaque {
                Color(red: 0.10, green: 0.115, blue: 0.15)
            } else if #available(macOS 26, *) {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                Glass()
            }
            LinearGradient(
                colors: [colors[0].opacity(opaque ? 0.5 : shade), colors[1].opacity(opaque ? 0.6 : shade + 0.14)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            if board.dynamic && !opaque {
                let sky: Color =
                    hour < 6 ? .indigo : hour < 10 ? .orange : hour < 17 ? .cyan : hour < 21 ? .pink : .purple
                RadialGradient(
                    colors: [sky.opacity(0.29), .clear], center: UnitPoint(x: Double(hour) / 24, y: 0.09),
                    startRadius: 0, endRadius: 420)
            }
            if let artwork, !opaque {
                LinearGradient(
                    colors: [artwork.tint.opacity(0.25), .clear, artwork.tint.opacity(0.10)],
                    startPoint: .topTrailing, endPoint: .bottomLeading)
            }
            RadialGradient(
                colors: [style.accent.color.opacity(opaque ? 0 : 0.12), .clear], center: .topLeading, startRadius: 0,
                endRadius: 330)
        }
    }
}
