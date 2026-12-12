import SwiftUI

// MARK: - Toast

/// Short message at the bottom of the screen (Android Toast), with a spring entrance.
@MainActor
public final class ToastCenter: ObservableObject {
    public static let shared = ToastCenter()
    @Published public private(set) var text: String?
    @Published public private(set) var isError = false
    private var hideTask: Task<Void, Never>?

    public func show(_ text: String, error: Bool = false, seconds: Double = 2.2) {
        hideTask?.cancel()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.78)) { self.text = text; self.isError = error }
        if error { Haptics.error() }
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) { self?.text = nil }
        }
    }
}

struct ToastHost: View {
    @ObservedObject var center = ToastCenter.shared
    @Environment(\.tbh) private var c
    var body: some View {
        VStack {
            Spacer()
            if let t = center.text {
                Text(t)
                    .font(.inter(size: 14, weight: .semiBold))
                    .foregroundColor(c.isDark ? .black : .white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Capsule().fill(center.isError ? TbhPalette.red : (c.isDark ? Color.white : Color(hex: 0x1C1C1E))))
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Bottom sheet

/// A bottom sheet drawn in the same window (iOS 15 has no sized sheets):
/// dimmed scrim, spring slide-up, drag down to dismiss, grabber, rounded top corners.
public struct TbhBottomSheet<Content: View>: View {
    @Binding var isPresented: Bool
    var background: Color?
    var cornerRadius: CGFloat = 24
    var showGrabber = true
    let content: () -> Content
    @Environment(\.tbh) private var c
    @State private var drag: CGFloat = 0

    public init(isPresented: Binding<Bool>, background: Color? = nil, cornerRadius: CGFloat = 24,
                showGrabber: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        _isPresented = isPresented; self.background = background; self.cornerRadius = cornerRadius
        self.showGrabber = showGrabber; self.content = content
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if isPresented {
                c.scrim
                    .ignoresSafeArea()
                    .opacity(max(0, 1 - Double(drag) / 400))
                    .onTapGesture { dismiss() }
                    .transition(.opacity)
                VStack(spacing: 0) {
                    if showGrabber {
                        Capsule().fill(c.border).frame(width: 36, height: 4).padding(.top, 10).padding(.bottom, 8)
                    }
                    content()
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, bottomInset)
                .background(
                    RoundedCorners(radius: cornerRadius, corners: [.topLeft, .topRight])
                        .fill(background ?? c.surface)
                        .ignoresSafeArea(edges: .bottom)
                )
                .offset(y: drag)
                .gesture(
                    DragGesture()
                        .onChanged { v in drag = v.translation.height > 0 ? v.translation.height : v.translation.height / 6 }
                        .onEnded { v in
                            if v.translation.height > 120 || v.predictedEndTranslation.height > 300 { dismiss() }
                            else { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { drag = 0 } }
                        }
                )
                .transition(.move(edge: .bottom))
                .zIndex(1)
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: isPresented)
        .onChange(of: isPresented) { if $0 { drag = 0 } }
    }

    private var bottomInset: CGFloat { 0 }

    private func dismiss() {
        Haptics.soft()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.9)) { isPresented = false }
    }
}

public struct RoundedCorners: Shape {
    var radius: CGFloat
    var corners: UIRectCorner
    public init(radius: CGFloat, corners: UIRectCorner) { self.radius = radius; self.corners = corners }
    public func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: rect, byRoundingCorners: corners,
                          cornerRadii: CGSize(width: radius, height: radius)).cgPath)
    }
}

// MARK: - Dialog

/// Centered dialog card with a spring pop (Android AlertDialog look).
public struct TbhDialog<Content: View>: View {
    @Binding var isPresented: Bool
    let content: () -> Content
    @Environment(\.tbh) private var c
    public init(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        _isPresented = isPresented; self.content = content
    }
    public var body: some View {
        ZStack {
            if isPresented {
                c.scrim.ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { isPresented = false } }
                    .transition(.opacity)
                content()
                    .padding(22)
                    .frame(maxWidth: 340)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.surface))
                    .shadow(color: .black.opacity(0.25), radius: 30, y: 10)
                    .padding(.horizontal, 28)
                    .transition(.scale(scale: 0.86).combined(with: .opacity))
                    .zIndex(1)
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.78), value: isPresented)
    }
}
