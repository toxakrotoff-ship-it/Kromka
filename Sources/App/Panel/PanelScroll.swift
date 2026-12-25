import SwiftUI

struct PanelScroll<Items: View>: View {
    let fit: (CGFloat, CGFloat) -> Void
    let presentation: Int
    @ViewBuilder let items: () -> Items
    @State private var bounds = CGRect.zero
    @State private var visible = false
    @State private var motion = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { viewport in
            ScrollView(.vertical, showsIndicators: false) {
                items()
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named("shelfScroll"))
                    } action: { next in
                        if bounds.height > 0 && abs(next.minY - bounds.minY) > 0.1 {
                            visible = true
                            motion += 1
                        }
                        bounds = next
                    }
            }
            .coordinateSpace(name: "shelfScroll")
            .scrollIndicators(.hidden, axes: .vertical)
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: viewport.size.width, height: viewport.size.height)
            .overlay(alignment: .topTrailing) {
                if let bar = PanelLayout.thumb(
                    content: bounds.height, viewport: viewport.size.height, offset: -bounds.minY)
                {
                    Capsule().fill(.white.opacity(0.36))
                        .frame(width: bar.width, height: bar.height)
                        .offset(x: 9, y: bar.minY)
                        .opacity(visible ? 1 : 0)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .task(id: CGSize(width: bounds.height, height: viewport.size.height)) {
                guard !Task.isCancelled else { return }
                fit(bounds.height, viewport.size.height)
            }
            .task(id: presentation) {
                // The same hosting view can be shown again with unchanged content but an estimated window height.
                do { try await Task.sleep(for: .milliseconds(90)) } catch { return }
                fit(bounds.height, viewport.size.height)
            }
            .task(id: motion) {
                guard visible else { return }
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { visible = false }
            }
        }
    }
}
