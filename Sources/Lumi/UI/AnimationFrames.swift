import SwiftUI

/// A leaf binds to a board's clock when available, or owns a timer for standalone use.
struct AnimationFrames<Content: View>: View {
    @Environment(AnimationFrameClock.self) private var clock: AnimationFrameClock?
    let rate: AnimationFrameRate
    @ViewBuilder let content: (TimeInterval) -> Content

    var body: some View {
        if let clock {
            content(clock.time(for: rate))
        } else {
            StandaloneAnimationFrames(rate: rate, content: content)
        }
    }
}

private struct StandaloneAnimationFrames<Content: View>: View {
    @State private var clock = AnimationFrameClock()
    let rate: AnimationFrameRate
    let content: (TimeInterval) -> Content

    var body: some View {
        content(clock.time(for: rate))
            .onAppear { clock.update(rates: [rate]) }
            .onChange(of: rate) { _, newRate in clock.update(rates: [newRate]) }
            .onDisappear { clock.update(rates: []) }
    }
}
