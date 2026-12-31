import SwiftUI

/// Sends an anonymous message like the website's /send/[slug] page (Android WebSendApi.kt):
/// multipart POST to /api/messages with the message, slug, optional image and the IP-based
/// hint data from /api/ip and /api/geo. Works signed out too. No GPS, no permission prompt.
enum WebSendApi {
    struct SenderHints {
        var ipAddress, country, city, region, latitude, longitude: String?
        var browserName = "TBH App"
        var phoneType = "iPhone"
    }

    struct SendError: Error { let status: Int; let detail: String }

    // www directly: the apex domain redirects, and a POST must not be redirected.
    private static let base = "https://www.tbht.link"

    static func fetchSenderHints() async -> SenderHints {
        async let ip = getJson("\(base)/api/ip")
        async let geo = getJson("\(base)/api/geo")
        let (i, g) = await (ip, geo)
        func str(_ j: [String: Any]?, _ k: String) -> String? {
            guard let v = j?[k], !(v is NSNull) else { return nil }
            let s = "\(v)".trimmingCharacters(in: .whitespaces)
            return s.isEmpty ? nil : s
        }
        return SenderHints(ipAddress: str(i, "ip"), country: str(g, "country"), city: str(g, "city"),
                           region: str(g, "region"), latitude: str(g, "latitude"), longitude: str(g, "longitude"))
    }

    static func send(slug: String, message: String, hints: SenderHints?, image: Data? = nil) async throws {
        let h = hints ?? SenderHints()
        let boundary = "----TBHBoundary" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        var body = Data()
        func field(_ name: String, _ value: String?) {
            guard let value, !value.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append(value.data(using: .utf8)!)
            body.append("\r\n".data(using: .utf8)!)
        }
        field("message", message)
        field("slug", slug)
        if let image {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"; filename=\"image.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
            body.append(image)
            body.append("\r\n".data(using: .utf8)!)
        }
        field("device_fingerprint", LocalUserStore.installId)
        field("ip_address", h.ipAddress); field("country", h.country); field("city", h.city)
        field("region", h.region); field("latitude", h.latitude); field("longitude", h.longitude)
        field("browser_name", h.browserName); field("phone_type", h.phoneType)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        var req = URLRequest(url: URL(string: "\(base)/api/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.upload(for: req, from: body, delegate: NoRedirect.shared)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            throw SendError(status: code, detail: (j?["error"] as? String) ?? (j?["details"] as? String) ?? "HTTP \(code)")
        }
    }

    private static func getJson(_ url: String) async -> [String: Any]? {
        var req = URLRequest(url: URL(string: url)!)
        req.timeoutInterval = 6
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let res = try? await URLSession.shared.data(for: req),
              let code = (res.1 as? HTTPURLResponse)?.statusCode, (200..<300).contains(code) else { return nil }
        return (try? JSONSerialization.jsonObject(with: res.0)) as? [String: Any]
    }

    /// Refuses redirects so the POST body is never silently dropped.
    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        static let shared = NoRedirect()
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}

@MainActor
final class SendMessageModel: ObservableObject {
    @Published var message = ""
    @Published var image: UIImage?
    @Published var imageData: Data?
    @Published var targetUsername: String?
    @Published var targetPfp: String?
    @Published var targetLoaded = false
    @Published private(set) var sending = false
    @Published var error: String?

    private var hintsTask: Task<WebSendApi.SenderHints, Never>?

    func load(slug: String) {
        if hintsTask == nil { hintsTask = Task { await WebSendApi.fetchSenderHints() } }
        Task {
            let p = await Backend.profile(forSlug: slug)
            withAnimation(.easeOut(duration: 0.3)) {
                targetUsername = p?.username?.nonEmpty
                targetPfp = p?.pfp?.nonEmpty
                targetLoaded = true
            }
        }
    }

    func send(slug: String, onSent: @escaping () -> Void) {
        let text = message
        guard !sending, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || imageData != nil else { return }
        sending = true; error = nil
        Task {
            let hints = await hintsTask?.value
            do {
                try await WebSendApi.send(slug: slug, message: text, hints: hints, image: imageData)
                sending = false
                onSent()
            } catch {
                sending = false
                let ui = L10n.ui
                if let e = error as? WebSendApi.SendError {
                    switch e.status {
                    case 413: self.error = ui.imageTooLarge
                    case 404: self.error = ui.profileGone
                    default: self.error = "\(ui.genericError) (\(e.status))"
                    }
                } else { self.error = ui.noConnectionRetry }
                Haptics.error()
            }
        }
    }

    /// At most 1600 px on the long side, JPEG 0.82 (Vercel refuses bodies over ~4.5 MB).
    func setImage(_ data: Data) {
        guard let img = UIImage(data: data) else { return }
        let scale = min(1, 1600 / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default(); format.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: format).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
            image = out
            imageData = out.jpegData(compressionQuality: 0.82)
        }
    }

    func clearImage() { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { image = nil; imageData = nil } }
}

private enum L10n { static var ui: UiText { LanguageManager.current.ui } }

/// tbht.link/send/<slug> opened in the app (Android SendingPage.kt).
struct SendMessageScreen: View {
    let slug: String
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var L = LanguageManager.shared
    @StateObject private var vm = SendMessageModel()
    @State private var sent = false
    @State private var pulse = false
    @State private var appeared = false
    @FocusState private var focused: Bool
    @StateObject private var keyboard = KeyboardHeight()

    private let gradient = TbhPalette.sending
    private var canSend: Bool { (!vm.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.imageData != nil) && !vm.sending }

    var body: some View {
        ZStack {
            LinearGradient(colors: gradient, startPoint: .topTrailing, endPoint: .bottomLeading)
                .blur(radius: 20).scaleEffect(1.1).ignoresSafeArea()
            Color.black.opacity(0.45).ignoresSafeArea()

            if sent {
                MessageSentView(slug: slug, username: vm.targetUsername, pfp: vm.targetPfp, gradient: gradient,
                                onSendAnother: {
                                    vm.message = ""; vm.clearImage()
                                    withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { sent = false }
                                },
                                onGoToMain: goHome)
                    .transition(.asymmetric(insertion: .scale(scale: 0.85).combined(with: .opacity), removal: .opacity))
            } else {
                compose
                    .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 0.92).combined(with: .opacity)))
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            vm.load(slug: slug)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.82).delay(0.05)) { appeared = true }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    private var compose: some View {
        let ui = L.texts.ui
        return VStack(spacing: 0) {
            Spacer(minLength: 12).frame(maxHeight: keyboard.height > 0 ? 16 : .infinity)

            Text(ui.anonymousMessageBadge).font(.inter(size: 12, weight: .medium)).tracking(0.5)
                .foregroundColor(.white.opacity(0.8))
                .padding(.horizontal, 16).padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.12)))
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : -10)

            HStack(spacing: 14) {
                avatar(size: 56, font: 22)
                VStack(alignment: .leading, spacing: 0) {
                    Text(forLabel).font(.inter(size: 12)).tracking(1).foregroundColor(.white.opacity(0.55))
                    Text("@\(vm.targetUsername ?? "...")").font(.inter(size: 22, weight: .bold)).foregroundColor(.white)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .padding(.top, 20)
            .opacity(appeared ? 1 : 0).scaleEffect(appeared ? 1 : 0.9)

            card.padding(.top, 28)
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 24)

            Spacer(minLength: 16)

            sendButton
            if let e = vm.error {
                Text(e).font(.inter(size: 14)).foregroundColor(Color(hex: 0xFF6B6B))
                    .multilineTextAlignment(.center).padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Button { cancel() } label: {
                Text(L.texts.strings.cancel).font(.inter(size: 15)).foregroundColor(.white.opacity(0.45)).padding(8)
            }
            .padding(.top, 16)
            .padding(.bottom, keyboard.height > 0 ? keyboard.height - 20 : 32)
        }
        .padding(.horizontal, 24)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: vm.error)
        .animation(.easeOut(duration: 0.25), value: keyboard.height)
        .contentShape(Rectangle())
        .onTapGesture { focused = false }
    }

    private var card: some View {
        let ui = L.texts.ui
        return VStack(alignment: .leading, spacing: 0) {
            if let img = vm.image {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: img).resizable().scaledToFill()
                        .frame(maxWidth: .infinity).frame(height: 160).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Button { Haptics.tap(); vm.clearImage() } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                            .frame(width: 28, height: 28).background(Circle().fill(Color.black.opacity(0.6)))
                    }
                    .padding(6)
                }
                .padding(.bottom, 12)
                .transition(.scale(scale: 0.9, anchor: .top).combined(with: .opacity))
            }
            ZStack(alignment: .topLeading) {
                if vm.message.isEmpty {
                    Text(vm.image != nil ? ui.captionPlaceholder : ui.writeMessagePlaceholder)
                        .font(.inter(size: 18)).foregroundColor(.white.opacity(0.38)).lineSpacing(4)
                        .allowsHitTesting(false)
                }
                messageField
            }
            .frame(minHeight: 80, alignment: .topLeading)

            HStack {
                TBHPhotoPicker(maxDimension: 2400, onPick: { vm.setImage($0) }) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundColor(.white.opacity(vm.image != nil ? 1 : 0.55))
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.12)))
                }
                Spacer()
                Text("\(vm.message.count)/300").font(.inter(size: 11)).monospacedDigit()
                    .foregroundColor(.white.opacity(vm.message.count > 250 ? 0.85 : 0.35))
                    .animation(.easeOut(duration: 0.2), value: vm.message.count > 250)
            }
            .padding(.top, 14)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white.opacity(0.10)))
    }

    @ViewBuilder private var messageField: some View {
        if #available(iOS 16.0, *) {
            TextField("", text: $vm.message, axis: .vertical)
                .lineLimit(1...6)
                .modifier(MessageFieldStyle(text: $vm.message))
                .focused($focused)
        } else {
            TextEditor(text: $vm.message)
                .modifier(MessageFieldStyle(text: $vm.message))
                .focused($focused)
                .frame(height: 100)
                .onAppear { UITextView.appearance().backgroundColor = .clear }
        }
    }

    private var sendButton: some View {
        let ui = L.texts.ui
        return Button {
            focused = false
            Haptics.medium()
            vm.send(slug: slug) {
                Haptics.success()
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { sent = true }
            }
        } label: {
            ZStack {
                if canSend || vm.sending {
                    LinearGradient(colors: gradient, startPoint: .leading, endPoint: .trailing)
                } else {
                    LinearGradient(colors: [.white.opacity(0.12), .white.opacity(0.08)], startPoint: .leading, endPoint: .trailing)
                }
                if vm.sending {
                    ProgressView().tint(.white)
                } else {
                    Text(canSend ? ui.sendAnonymously : ui.writeSomething)
                        .font(.inter(size: 17, weight: .bold))
                        .foregroundColor(canSend ? .white : .white.opacity(0.3))
                        .transition(.opacity)
                }
            }
            .frame(height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .shadow(color: gradient[1].opacity(canSend ? 0.45 : 0), radius: 18, y: 6)
            .scaleEffect(canSend && pulse ? 1.03 : 1)
        }
        .buttonStyle(PressableStyle(scale: 0.92, haptic: false))
        .disabled(!canSend)
        .animation(.easeInOut(duration: 0.25), value: canSend)
    }

    private func avatar(size: CGFloat, font: CGFloat) -> some View {
        ZStack {
            Color.white.opacity(0.15)
            if let url = vm.targetPfp {
                RemoteImage(url: url) { initial(font) }
            } else if vm.targetLoaded {
                initial(font)
            } else {
                ProgressView().tint(.white.opacity(0.5))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    private func initial(_ font: CGFloat) -> some View {
        ZStack {
            Color.white.opacity(0.2)
            Text(vm.targetUsername?.first.map { String($0).uppercased() } ?? "?")
                .font(.inter(size: font, weight: .bold)).foregroundColor(.white)
        }
    }

    /// Android shows the French "Pour" in every language; this follows the app language.
    private var forLabel: String {
        switch L.language {
        case .french: return "Pour"
        case .spanish, .portuguese: return "Para"
        case .german: return "Für"
        case .polish: return "Dla"
        case .russian: return "Для"
        case .japanese: return "宛先"
        case .chinese: return "给"
        case .taiwanese: return "給"
        default: return "To"
        }
    }

    private func cancel() {
        focused = false
        router.pop()
    }

    /// Signed in: back to the main screen. Signed out: to sign-up, a chance to grab them.
    private func goHome() {
        router.stack.removeAll()
        router.go(SB.currentUserId != nil ? .main : .auth)
    }
}

private struct MessageFieldStyle: ViewModifier {
    @Binding var text: String
    func body(content: Content) -> some View {
        content
            .font(.inter(size: 18)).foregroundColor(.white).accentColor(.white)
            .lineSpacing(4)
            .onChange(of: text) { if $0.count > 300 { text = String($0.prefix(300)) } }
    }
}

private struct MessageSentView: View {
    let slug: String
    let username: String?
    let pfp: String?
    let gradient: [Color]
    let onSendAnother: () -> Void
    let onGoToMain: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @State private var check = false
    @State private var content = false
    @State private var ring = false

    var body: some View {
        let ui = L.texts.ui
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                Circle().stroke(gradient[0].opacity(0.5), lineWidth: 2)
                    .frame(width: 100, height: 100)
                    .scaleEffect(ring ? 1.8 : 1).opacity(ring ? 0 : 1)
                Circle().fill(LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 100, height: 100)
                Image(systemName: "checkmark").font(.system(size: 44, weight: .bold)).foregroundColor(.white)
                    .scaleEffect(check ? 1 : 0.3).rotationEffect(.degrees(check ? 0 : -30))
            }
            .scaleEffect(check ? 1 : 0)

            Text(ui.messageSent).font(.inter(size: 28, weight: .extraBold)).foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.top, 28).scaleEffect(check ? 1 : 0.6).opacity(check ? 1 : 0)

            HStack(spacing: 10) {
                ZStack {
                    Color.white.opacity(0.2)
                    if let pfp { RemoteImage(url: pfp) { letter } } else { letter }
                }
                .frame(width: 28, height: 28).clipShape(Circle())
                Text("@\(username ?? slug)").font(.inter(size: 15, weight: .semiBold)).foregroundColor(.white)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Capsule().fill(Color.white.opacity(0.10)))
            .padding(.top, 8)
            .opacity(check ? 1 : 0)

            Text(ui.messageSentSub).font(.inter(size: 14)).foregroundColor(.white.opacity(0.55))
                .multilineTextAlignment(.center).lineSpacing(4)
                .padding(.top, 16).opacity(content ? 1 : 0)

            Button(action: onSendAnother) {
                Text(ui.sendAnother).font(.inter(size: 16, weight: .bold)).foregroundColor(.black)
                    .frame(maxWidth: .infinity).frame(height: 58)
                    .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white))
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 48)
            .opacity(content ? 1 : 0).offset(y: content ? 0 : 20)

            Button(action: onGoToMain) {
                HStack(spacing: 8) {
                    Text("📥").font(.system(size: 18))
                    Text(ui.getMyMessages).font(.inter(size: 16, weight: .bold)).foregroundColor(.white)
                }
                .frame(maxWidth: .infinity).frame(height: 58)
                .background(LinearGradient(colors: gradient, startPoint: .leading, endPoint: .trailing))
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 12)
            .opacity(content ? 1 : 0).offset(y: content ? 0 : 28)

            Text(ui.shareProfileToReceive).font(.inter(size: 12)).foregroundColor(.white.opacity(0.4))
                .multilineTextAlignment(.center).padding(.top, 12).opacity(content ? 1 : 0)
            Spacer()
        }
        .padding(.horizontal, 32)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.5)) { check = true }
            withAnimation(.easeOut(duration: 1.1).delay(0.15)) { ring = true }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.85).delay(0.2)) { content = true }
        }
    }

    private var letter: some View {
        Text(username?.first.map { String($0).uppercased() } ?? "?")
            .font(.inter(size: 12, weight: .bold)).foregroundColor(.white)
    }
}
