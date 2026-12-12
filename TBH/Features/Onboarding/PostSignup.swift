import SwiftUI

/// Android PostSignupViewModel.
@MainActor
final class PostSignupViewModel: ObservableObject {
    @Published var username = ""
    @Published var birthYear = 0
    @Published var photo: UIImage?
    @Published var photoData: Data?
    @Published var isLoading = false
    @Published var error: String?

    func finalizeProfile(onDone: @escaping () -> Void) {
        let t = LanguageManager.shared.texts
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, birthYear != 0 else { error = t.strings.pleaseEnterValidEmail; return }
        isLoading = true; error = nil
        Task {
            let ok = await Backend.finalizeUserProfile(username: name, birthYear: birthYear)
            isLoading = false
            if ok { Haptics.success(); onDone() }
            else { Haptics.error(); error = t.ui.saveProfileFailed }
        }
    }

    func uploadAndFinish(onDone: @escaping () -> Void) {
        guard let data = photoData else {
            if let uid = SB.currentUserId { LocalUserStore.setHasCompletedProfile(uid, true) }
            LocalUserStore.isOnboardingPending = false
            onDone(); return
        }
        guard !isLoading else { return }
        isLoading = true; error = nil
        Task {
            guard let uid = SB.currentUserId else {
                isLoading = false; error = LanguageManager.shared.texts.ui.photoUploadFailed; return
            }
            var url = await Backend.uploadProfilePicture(userId: uid, jpeg: data)
            if url == nil {
                // One retry: the first request after the picker often fails on mobile data.
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                url = await Backend.uploadProfilePicture(userId: uid, jpeg: data)
            }
            isLoading = false
            guard let url else { Haptics.error(); error = LanguageManager.shared.texts.ui.photoUploadFailed; return }
            LocalUserStore.updateCachedPfp(url)
            LocalUserStore.setHasCompletedProfile(uid, true)
            LocalUserStore.isOnboardingPending = false
            Haptics.success()
            onDone()
        }
    }
}

/// Username + birth year, then profile photo. Resumes at the photo step if the app was killed.
struct PostSignupFlow: View {
    @StateObject private var vm = PostSignupViewModel()
    @EnvironmentObject private var router: AppRouter
    @State private var showPhoto = LocalUserStore.isOnboardingPending

    var body: some View {
        ZStack {
            if !showPhoto {
                UsernameAndBirthPage(vm: vm) {
                    LocalUserStore.isOnboardingPending = true
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { showPhoto = true }
                }
                .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
            } else {
                ProfilePicturePage(vm: vm) { router.go(.questions) }
                    .transition(.move(edge: .trailing))
            }
        }
    }
}

// MARK: - Username + birth year

struct UsernameAndBirthPage: View {
    @ObservedObject var vm: PostSignupViewModel
    let onNext: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var visible = false
    @State private var showYears = false
    @State private var tempYear = 2000
    @FocusState private var nameFocused: Bool

    var body: some View {
        let s = L.texts.strings
        let canNext = vm.username.trimmingCharacters(in: .whitespaces).count >= 2 && vm.birthYear != 0
        ZStack {
            VStack(spacing: 0) {
                Spacer().frame(height: 60)
                Text(s.almostThere).font(.inter(size: 28, weight: .bold)).foregroundColor(c.textPrimary)
                Text(s.pickUsernameAndBirthday).font(.inter(size: 14)).foregroundColor(c.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 6).padding(.bottom, 36)

                HStack(spacing: 2) {
                    Text("@").font(.inter(size: 18, weight: .bold)).foregroundColor(c.textPrimary)
                    TextField("", text: $vm.username)
                        .placeholder(when: vm.username.isEmpty) {
                            Text(s.username).font(.inter(size: 18, weight: .semiBold)).foregroundColor(c.textTertiary)
                        }
                        .font(.inter(size: 18, weight: .semiBold))
                        .foregroundColor(c.textPrimary)
                        .accentColor(c.textPrimary)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .textContentType(.username)
                        .submitLabel(.next)
                        .focused($nameFocused)
                        .onSubmit { nameFocused = false; openYears() }
                }
                .padding(.horizontal, 18)
                .frame(height: 64)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.surfaceVariant))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(nameFocused ? c.textPrimary : .clear, lineWidth: 1.5))
                .animation(.easeOut(duration: 0.2), value: nameFocused)

                Spacer().frame(height: 16)

                Button(action: openYears) {
                    Text(vm.birthYear == 0 ? s.birthYear : "\(vm.birthYear)")
                        .font(.inter(size: 18, weight: .semiBold))
                        .foregroundColor(vm.birthYear == 0 ? c.textTertiary : c.textPrimary)
                        .frame(maxWidth: .infinity).frame(height: 64)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.surfaceVariant))
                        .id(vm.birthYear)
                        .transition(.opacity)
                }
                .buttonStyle(PressableStyle(scale: 0.98))

                if let e = vm.error {
                    Text(e).font(.inter(size: 13)).foregroundColor(TbhPalette.red)
                        .multilineTextAlignment(.center).padding(.top, 12)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                Spacer()
                TbhPrimaryButton(s.next, height: 72, enabled: canNext || vm.isLoading, loading: vm.isLoading) {
                    hideKeyboard()
                    vm.finalizeProfile(onDone: onNext)
                }
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 28)
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 16)
            .background(c.background.ignoresSafeArea().onTapGesture { hideKeyboard() })

            TbhBottomSheet(isPresented: $showYears) {
                VStack(spacing: 0) {
                    Text(s.birthYear).font(.inter(size: 18, weight: .bold)).foregroundColor(c.textPrimary)
                        .padding(.bottom, 4)
                    Picker("", selection: $tempYear) {
                        ForEach((1930...2015).reversed(), id: \.self) { y in
                            Text(String(y)).font(.inter(size: 20, weight: .semiBold)).tag(y)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 216)
                    .onChange(of: tempYear) { _ in Haptics.select() }
                    TbhPrimaryButton(s.next, height: 52, font: .inter(size: 16, weight: .semiBold)) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { vm.birthYear = tempYear }
                        showYears = false
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: vm.error)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.85).delay(0.08)) { visible = true }
        }
    }

    private func openYears() {
        hideKeyboard()
        tempYear = vm.birthYear == 0 ? 2000 : vm.birthYear
        Haptics.tap()
        showYears = true
    }
}

// MARK: - Profile photo

struct ProfilePicturePage: View {
    @ObservedObject var vm: PostSignupViewModel
    let onFinish: () -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var visible = false

    var body: some View {
        let s = L.texts.strings
        let ui = L.texts.ui
        VStack(spacing: 0) {
            Spacer().frame(height: 48)
            Text(s.choosePhoto).font(.inter(size: 28, weight: .bold)).foregroundColor(c.textPrimary)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 8)
            Text(s.thisIsWhatPeopleSee).font(.inter(size: 14)).foregroundColor(c.textTertiary)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 48)

            TBHPhotoPicker(maxDimension: 1024, onPick: setPhoto) {
                ZStack {
                    Circle().fill(c.surfaceVariant)
                    if let img = vm.photo {
                        Image(uiImage: img).resizable().scaledToFill()
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    } else {
                        VStack(spacing: 10) {
                            ZStack {
                                Circle().fill(c.surfaceStrong).frame(width: 54, height: 54)
                                Image(systemName: "camera.fill").font(.system(size: 22)).foregroundColor(c.textSecondary)
                            }
                            Text(ui.add).font(.inter(size: 13, weight: .semiBold)).foregroundColor(c.textSecondary)
                        }
                    }
                }
                .frame(width: 170, height: 170)
                .clipShape(Circle())
                .overlay(Circle().stroke(vm.photo != nil ? c.textPrimary : c.border, lineWidth: vm.photo != nil ? 3 : 1.5))
                .shadow(color: .black.opacity(vm.photo != nil ? 0.18 : 0), radius: 18, y: 8)
                .scaleEffect(visible ? 1 : 0.85)
            }

            Spacer().frame(height: 28)

            TBHPhotoPicker(maxDimension: 1024, onPick: setPhoto) {
                HStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle").font(.system(size: 15, weight: .medium))
                    Text(vm.photo != nil ? ui.changePhoto : ui.chooseFromGallery).font(.inter(size: 14, weight: .semiBold))
                }
                .foregroundColor(c.textPrimary)
                .padding(.horizontal, 22).frame(height: 48)
                .background(Capsule().fill(c.surfaceVariant))
            }

            if vm.photo != nil {
                Button {
                    Haptics.tap()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { vm.photo = nil; vm.photoData = nil }
                } label: {
                    Text(ui.removePhoto).font(.inter(size: 13, weight: .medium)).foregroundColor(Color(hex: 0xFF3B30))
                        .padding(10)
                }
                .padding(.top, 4)
                .transition(.opacity)
            }

            Spacer()
            if let e = vm.error {
                Text(e).font(.inter(size: 13)).foregroundColor(TbhPalette.red).multilineTextAlignment(.center)
                    .padding(.bottom, 12)
            }
            TbhPrimaryButton(s.finish, height: 60, loading: vm.isLoading, font: .inter(size: 18, weight: .semiBold)) {
                vm.uploadAndFinish(onDone: onFinish)
            }
            if vm.photo == nil {
                Button { vm.uploadAndFinish(onDone: onFinish) } label: {
                    Text(ui.skipForNow).font(.inter(size: 14, weight: .medium)).foregroundColor(c.textTertiary)
                        .frame(height: 44).padding(.horizontal, 16)
                }
                .disabled(vm.isLoading)
                .padding(.top, 8)
            } else {
                Spacer().frame(height: 16)
            }
            Spacer().frame(height: 16)
        }
        .padding(.horizontal, 28)
        .opacity(visible ? 1 : 0)
        .background(c.background.ignoresSafeArea())
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.75).delay(0.12)) { visible = true } }
    }

    /// Square centre crop (Android crops 1:1 with uCrop).
    private func setPhoto(_ data: Data) {
        guard let img = UIImage(data: data) else { return }
        let side = min(img.size.width, img.size.height)
        let rect = CGRect(x: (img.size.width - side) / 2, y: (img.size.height - side) / 2, width: side, height: side)
        let format = UIGraphicsImageRendererFormat.default(); format.scale = 1
        let square = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            img.draw(at: CGPoint(x: -rect.minX, y: -rect.minY))
        }
        Haptics.success()
        withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) {
            vm.photo = square
            vm.photoData = square.jpegData(compressionQuality: 0.9)
        }
    }
}
