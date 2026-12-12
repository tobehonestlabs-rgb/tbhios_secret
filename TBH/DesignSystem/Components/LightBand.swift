import SwiftUI

/// Dark background with a soft band of white light slowly panning across (Android LightBandBackground),
/// plus scanlines and a bottom readability shade. Uses TimelineView so it runs on the render loop.
public struct LightBandBackground: View {
    var speedSeconds: Double = 14
    var bold: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animationsPaused) private var paused
    @State private var start = Date()
    @State private var appeared = false

    public init(speedSeconds: Double = 14, bold: Bool = false) {
        self.speedSeconds = speedSeconds; self.bold = bold
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack {
                TbhPalette.night
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || paused)) { ctx in
                    band(size: geo.size, f: reduceMotion ? 0.5 : fraction(at: ctx.date))
                }
                .opacity(appeared ? 1 : 0)
                scanlines(size: geo.size)
                LinearGradient(colors: [.clear, TbhPalette.night.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                Color.black.opacity(bold ? 0.38 : 0.12)
            }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.linear(duration: 0.6)) { appeared = true } }
    }

    /// 0 → 1 → 0 with ease-in-out, period 2 × speed (RepeatMode.Reverse).
    private func fraction(at date: Date) -> CGFloat {
        let t = date.timeIntervalSince(start) / speedSeconds
        let phase = t.truncatingRemainder(dividingBy: 2)
        let linear = phase < 1 ? phase : 2 - phase
        return CGFloat(linear * linear * (3 - 2 * linear))
    }

    private func band(size: CGSize, f: CGFloat) -> some View {
        let glow: Double = bold ? 0.5 : 1
        let bw = size.width * 2.2, bh = size.height * 2.2
        let left = -(bw - size.width) * f, top = -(bh - size.height) * f
        let center = CGPoint(x: left + bw / 2, y: top + bh / 2)
        let rad = 115.0 * .pi / 180
        let dir = CGPoint(x: sin(rad), y: -cos(rad))
        let len = abs(bw * dir.x) + abs(bh * dir.y)
        let half = CGPoint(x: dir.x * len / 2, y: dir.y * len / 2)
        let s = CGPoint(x: (center.x - half.x) / max(size.width, 1), y: (center.y - half.y) / max(size.height, 1))
        let e = CGPoint(x: (center.x + half.x) / max(size.width, 1), y: (center.y + half.y) / max(size.height, 1))
        return LinearGradient(stops: [
            .init(color: Color.white.opacity(0.55 * glow), location: 0),
            .init(color: TbhPalette.night, location: 0.45),
            .init(color: Color(hex: 0xD9DCE6).opacity(0.35 * glow), location: 1),
        ], startPoint: UnitPoint(x: s.x, y: s.y), endPoint: UnitPoint(x: e.x, y: e.y))
    }

    private func scanlines(size: CGSize) -> some View {
        let step: CGFloat = bold ? 7 : 4, line: CGFloat = bold ? 3 : 1
        return Path { p in
            var y: CGFloat = 0
            while y < size.height { p.addRect(CGRect(x: 0, y: y, width: size.width, height: line)); y += step }
        }
        .fill(Color.black.opacity(bold ? 0.32 : 0.10))
        .drawingGroup()
    }
}

/// Shimmer: a soft, wide band of light gliding across the content, clipped to the content's
/// own shapes (skeleton bones, a button), not drawn over the gaps between them. Driven by the
/// render clock, so every shimmer on screen moves in step and never restarts on re-render.
struct LoadingShimmer: ViewModifier {
    let active: Bool
    var highlight: Color = .white
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tbh) private var c
    @Environment(\.animationsPaused) private var paused

    static let epoch = Date(timeIntervalSinceReferenceDate: 0)
    private let period = 1.5

    func body(content: Content) -> some View {
        content
            .overlay(
                Group {
                    if active {
                        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion || paused)) { ctx in
                            GeometryReader { geo in band(size: geo.size, t: progress(ctx.date)) }
                        }
                        .mask(content)
                        .transition(.opacity)
                    }
                }
                .allowsHitTesting(false)
            )
            .opacity(active && reduceMotion ? 0.7 : 1)
            .animation(.easeInOut(duration: 0.25), value: active)
    }

    /// 0 → 1 per sweep with ease-in-out, then a short rest before the next one.
    private func progress(_ date: Date) -> CGFloat {
        if reduceMotion { return 0.5 }
        let cycle = period + 0.35
        let raw = date.timeIntervalSince(Self.epoch).truncatingRemainder(dividingBy: cycle) / period
        let x = min(1, raw)
        return CGFloat(x * x * (3 - 2 * x))
    }

    private func band(size: CGSize, t: CGFloat) -> some View {
        let width = max(size.width, 120) * 0.9
        let strength = (highlight == .white && c.isDark) ? 0.18 : 0.6
        let travel = size.width + width
        return LinearGradient(stops: [
            .init(color: highlight.opacity(0), location: 0),
            .init(color: highlight.opacity(strength * 0.5), location: 0.35),
            .init(color: highlight.opacity(strength), location: 0.5),
            .init(color: highlight.opacity(strength * 0.5), location: 0.65),
            .init(color: highlight.opacity(0), location: 1),
        ], startPoint: .leading, endPoint: .trailing)
        .frame(width: width, height: size.height * 3)
        .rotationEffect(.degrees(18))
        .offset(x: -width + t * travel, y: -size.height)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }
}

public extension View {
    func loadingShimmer(_ active: Bool, highlight: Color = .white) -> some View {
        modifier(LoadingShimmer(active: active, highlight: highlight))
    }
}

// MARK: - Pausing hidden animations

private struct AnimationsPausedKey: EnvironmentKey { static let defaultValue = false }

public extension EnvironmentValues {
    /// True when the view is covered (a screen is pushed on top, or its tab page is off screen).
    /// Looping animations stop then, so an iPhone 7 only animates what you can see.
    var animationsPaused: Bool {
        get { self[AnimationsPausedKey.self] }
        set { self[AnimationsPausedKey.self] = newValue }
    }
}

private struct LoopWhileVisible: ViewModifier {
    @Environment(\.animationsPaused) private var paused
    let start: () -> Void
    let stop: () -> Void
    func body(content: Content) -> some View {
        content
            .onAppear { if !paused { start() } }
            .onChange(of: paused) { p in
                if p {
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) { stop() }
                } else { start() }
            }
    }
}

public extension View {
    /// Starts a looping animation on appear, stops it while the view is covered, restarts it after.
    func loopWhileVisible(start: @escaping () -> Void, stop: @escaping () -> Void) -> some View {
        modifier(LoopWhileVisible(start: start, stop: stop))
    }
}
