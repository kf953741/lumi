import AppKit
import SwiftUI

struct FloatingBoardView: View {
    @ObservedObject var store: MonitorStore
    @State private var animationClock = AnimationFrameClock()
    var onDockToNotch: () -> Void
    var onOpenSettings: () -> Void
    var onHide: () -> Void

    private var surface: BoardSurfaceTheme {
        store.floatingAppearance == .oatLight ? .oatLight : .charcoal
    }

    private var animationRates: Set<AnimationFrameRate> {
        BoardAnimationCadence(
            mood: store.mascotMood,
            isExpanded: true,
            runningCount: store.totalRunningCount,
            needsInputCount: store.totalNeedsInputCount
        ).rates
    }

    var body: some View {
        ZStack {
            // Warm Charcoal (dark) OR Morning Oat Cream (light) frosted glass backdrop
            ZStack {
                LiquidGlassBackdrop(material: surface.isLight ? .popover : .hudWindow, isLight: surface.isLight)
                LinearGradient(
                    colors: [surface.shellTop, surface.shellBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: surface.rimColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.85
                    )
            )

            StudioBentoBoardView(
                store: store,
                inNotch: false,
                surface: surface,
                lookModel: nil,
                onSwitchMode: onDockToNotch,
                onOpenSettings: onOpenSettings,
                onHide: onHide
            )
        }
        .preferredColorScheme(surface.isLight ? .light : .dark)
        .frame(minWidth: 420, minHeight: 410)
        .environment(animationClock)
        .onAppear { animationClock.update(rates: animationRates) }
        .onChange(of: animationRates) { _, rates in animationClock.update(rates: rates) }
        .onDisappear { animationClock.update(rates: []) }
    }
}
