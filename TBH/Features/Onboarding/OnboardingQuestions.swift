import SwiftUI

/// The three "about you" questions after sign-up (Android OnBoardingScreen.kt pages 1-3).
/// Always light, like Android (white → #DDDDDD gradient, black selected tiles).
struct OnboardingQuestionsScreen: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var L = LanguageManager.shared
    @State private var page = 0
    @State private var answers: [Set<Int>] = [[], [], []]
    @State private var finishing = false

    private let black = Color(hex: 0x1C1B1B)

    var body: some View {
        let s = L.texts.strings
        let questions: [(String, [String])] = [
            (s.q1Title, [s.q1Opt1, s.q1Opt2, s.q1Opt3]),
            (s.q2Title, [s.q2Opt1, s.q2Opt2, s.q2Opt3, s.q2Opt4]),
            (s.q3Title, [s.q3Opt1, s.q3Opt2, s.q3Opt3]),
        ]
        let canNext = !answers[page].isEmpty

        VStack(spacing: 0) {
            // Top bar: back + segmented progress
            HStack(spacing: 8) {
                TbhBackButton {
                    if page > 0 { withAnimation(.spring(response: 0.45, dampingFraction: 0.88)) { page -= 1 } }
                }
                .opacity(page > 0 ? 1 : 0.35)
                .disabled(page == 0)
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { i in
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0xE0E0E0))
                                RoundedRectangle(cornerRadius: 6).fill(black)
                                    .frame(width: i <= page ? g.size.width : 0)
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
            .frame(height: 88)
            .padding(.horizontal, 32)

            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { i in
                        QuestionPage(title: questions[i].0, options: questions[i].1,
                                     selected: answers[i], logos: i == 2 ? ["instagram", "snapchat", "whatsapp"] : nil) { idx in
                            Haptics.select()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                if answers[i].contains(idx) { answers[i].remove(idx) } else { answers[i].insert(idx) }
                            }
                        }
                        .frame(width: geo.size.width)
                        .opacity(i == page ? 1 : 0.4)
                    }
                }
                .offset(x: -CGFloat(page) * geo.size.width)
            }
            .clipped()

            TbhPrimaryButton(page == 2 ? s.finish : s.next, height: 68, enabled: canNext, loading: finishing,
                             fill: black, textColor: .white, font: .outfit(size: 20, weight: .extraBold)) {
                next()
            }
            .environment(\.tbh, .light)
            .padding(.horizontal, 32)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(LinearGradient(colors: [.white, Color(hex: 0xDDDDDD)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .environment(\.tbh, .light)
        .forceInterfaceStyle(.light)
    }

    private func next() {
        if page < 2 {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.88)) { page += 1 }
            return
        }
        // "Where will you post?" picks the big share button of the finale.
        let platform: String
        switch answers[2].min() {
        case 1: platform = "snapchat"
        case 2: platform = "whatsapp"
        default: platform = "instagram"
        }
        Haptics.success()
        router.go(.finale(platform: platform))
    }
}

private struct QuestionPage: View {
    let title: String
    let options: [String]
    let selected: Set<Int>
    let logos: [String]?
    let onToggle: (Int) -> Void
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 10)
            Text(title)
                .font(.outfit(size: 24, weight: .bold))
                .foregroundColor(Color(hex: 0x1C1B1B))
                .multilineTextAlignment(.center)
                .lineSpacing(compactScreen ? 2 : 6)
                // Small screens (iPhone 7/8/SE, 4.7"): shrink the question instead of cutting it with "…".
                .minimumScaleFactor(0.55)
                .padding(.horizontal, compactScreen ? 4 : 16)
                .frame(maxHeight: .infinity)
                .layoutPriority(1)
            Spacer().frame(height: 8)
            ForEach(Array(options.enumerated()), id: \.offset) { idx, text in
                OptionTile(text: text, isSelected: selected.contains(idx), logo: logos?[safe: idx]) { onToggle(idx) }
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 24)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.05 * Double(idx)), value: appeared)
            }
            Spacer().frame(height: 16)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 6)
        .onAppear { appeared = true }
    }
}

private struct OptionTile: View {
    let text: String
    let isSelected: Bool
    let logo: String?
    let action: () -> Void
    private let black = Color(hex: 0x1C1B1B)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                if let logo {
                    Image(logo).resizable().scaledToFit().frame(width: 36, height: 36)
                        .colorInvert(isSelected)
                }
                Text(text)
                    .font(.outfit(size: 18, weight: isSelected ? .bold : .semiBold))
                    .foregroundColor(isSelected ? .white : black)
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: logo == nil ? .center : .leading)
                if isSelected && logo != nil {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.white).font(.system(size: 20))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 20)
            .frame(height: compactScreen ? 54 : 64)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(isSelected ? black : .white))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.black.opacity(isSelected ? 0 : 0.094), lineWidth: 1))
            .scaleEffect(isSelected ? 1.0 : 0.985)
        }
        .buttonStyle(PressableStyle(scale: 0.96, haptic: false))
        .padding(.vertical, compactScreen ? 3 : 5)
    }
}

/// 4.7" iPhones and smaller (iPhone 7/8/SE are 667 pt tall).
private var compactScreen: Bool { UIScreen.main.bounds.height < 700 }

extension View {
    /// Inverts black-outline/white-fill logos on dark backgrounds (Android logoColorFilter).
    @ViewBuilder func colorInvert(_ on: Bool) -> some View {
        if on { self.colorInvert() } else { self }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
