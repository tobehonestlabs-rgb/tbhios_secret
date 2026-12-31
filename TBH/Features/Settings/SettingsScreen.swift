import SwiftUI

/// Settings (Android SettingsPage.kt): profile hero card, account, resources, log out.
/// iOS adds "Delete account" (App Store rule 5.1.1(v)), using the website's /api/user/delete.
struct SettingsScreen: View {
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var L = LanguageManager.shared
    @ObservedObject private var profile = ProfileStore.shared
    @Environment(\.tbh) private var c

    @State private var appeared = false
    @State private var showLanguage = false
    @State private var showEditName = false
    @State private var showLogout = false
    @State private var showDelete = false
    @State private var showShareGuide = false
    @State private var savingName = false
    @State private var uploadingPfp = false
    @State private var loggingOut = false
    @State private var deleting = false
    @State private var error: String?
    @State private var nameError: String?
    @State private var localPfp: UIImage?

    private let red = Color(hex: 0xFF3B30)
    private var username: String { profile.profile?.username ?? LocalUserStore.cachedProfile?.username ?? "" }
    private var slug: String { profile.profile?.cleanSlug ?? "" }

    var body: some View {
        let s = L.texts.strings
        let rules = SendRulesStrings.get(L.language)
        ZStack {
            c.backgroundGrouped.ignoresSafeArea()
            VStack(spacing: 0) {
                ZStack {
                    Text(s.settings).font(.outfit(size: 20, weight: .extraBold)).foregroundColor(c.textPrimary)
                    HStack { TbhBackButton { router.pop() }; Spacer() }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        hero.padding(.top, 12).appear(appeared, delay: 0)
                        if let e = error, !showEditName {
                            Text(e).font(.outfit(size: 13)).foregroundColor(red)
                                .multilineTextAlignment(.center).padding(.top, 10)
                                .transition(.opacity)
                        }

                        SettingsHeader(s.account).padding(.top, 28).appear(appeared, delay: 0.05)
                        SettingsCard {
                            SettingsRow(icon: "pencil", label: s.editProfile, sub: s.changeUsernameAndPhoto) { openEditName() }
                            SettingsDivider()
                            SettingsRow(icon: "globe", label: s.language, sub: "\(L.language.flag) \(L.language.nativeName)") { showLanguage = true }
                        }
                        .appear(appeared, delay: 0.08)

                        SettingsHeader(s.resources).padding(.top, 28).appear(appeared, delay: 0.11)
                        SettingsCard {
                            SettingsRow(icon: "questionmark.circle", label: s.howToShare, sub: s.learnHowToPost) { showShareGuide = true }
                            SettingsDivider()
                            SettingsRow(icon: "info.circle", label: s.aboutTBH, sub: s.aboutTBHSub) { open("https://tbht.link/about") }
                            SettingsDivider()
                            SettingsRow(icon: "square.and.arrow.up", label: s.followUsOnX, sub: "@tbh_studio", external: true) { open("https://x.com/tbh_studio") }
                            SettingsDivider()
                            SettingsRow(icon: "doc.text", label: s.termsAndConditions, sub: "tbht.link/legal", external: true) { open("https://tbht.link/legal") }
                            Group {
                                SettingsDivider()
                                SettingsRow(icon: "exclamationmark.shield", label: rules.standards, sub: "tbht.link/safety", external: true) { SendRules.openStandards() }
                                SettingsDivider()
                                SettingsRow(icon: "flag", label: rules.report, sub: SendRules.reportEmail, external: true) { SendRules.reportContent() }
                            }
                        }
                        .appear(appeared, delay: 0.14)

                        SettingsCard {
                            dangerRow(icon: "rectangle.portrait.and.arrow.right", label: loggingOut ? s.loggingOut : s.logout, busy: loggingOut) { showLogout = true }
                            SettingsDivider()
                            dangerRow(icon: "trash", label: deleting ? DeleteAccountStrings.current.deleting : DeleteAccountStrings.current.deleteAccount, busy: deleting) { showDelete = true }
                        }
                        .padding(.top, 28).appear(appeared, delay: 0.17)

                        VStack(spacing: 4) {
                            Text(s.versionFooter).font(.outfit(size: 12)).foregroundColor(c.textTertiary).tracking(0.5)
                            Text("Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")")
                                .font(.outfit(size: 11)).foregroundColor(c.textTertiary.opacity(0.7))
                        }
                        .padding(.top, 32).padding(.bottom, 24)
                    }
                    .padding(.horizontal, 20)
                }
            }

            languageDialog
            editNameDialog
            confirmDialog(isPresented: $showLogout, title: s.logoutConfirmTitle, message: s.logoutConfirmMessage, action: s.logout) { logout() }
            confirmDialog(isPresented: $showDelete, title: DeleteAccountStrings.current.deleteAccountQ,
                          message: DeleteAccountStrings.current.deleteWarning,
                          action: DeleteAccountStrings.current.yesDeleteEverything) { deleteAccount() }
            TbhBottomSheet(isPresented: $showShareGuide, cornerRadius: 28) {
                ShareTutorialContent(initial: .instagram, link: slug.isEmpty ? "" : "https://tbht.link/send/\(slug)",
                                     allowSwitch: true, launchesShare: false) { showShareGuide = false }
            }
        }
        .onAppear {
            profile.load()
            withAnimation(.spring(response: 0.55, dampingFraction: 0.85).delay(0.05)) { appeared = true }
        }
    }

    // MARK: Hero card

    private var hero: some View {
        let s = L.texts.strings
        return Button { openEditName() } label: {
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [Color(hex: 0x0D0D0D), Color(hex: 0x1A1A1A), Color(hex: 0x2A1A1F)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(hex: 0xFF6B6B).opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: 90)
                    .frame(width: 180, height: 180).offset(x: 50, y: -50)
                HStack(spacing: 0) {
                    TBHPhotoPicker(maxDimension: 1024, onPick: uploadPfp) { avatar }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("@\(username.isEmpty ? "..." : username)")
                            .font(.outfit(size: 18, weight: .bold)).foregroundColor(.white).lineLimit(1)
                        if !slug.isEmpty {
                            Text("tbht.link/send/\(slug)").font(.outfit(size: 12))
                                .foregroundColor(.white.opacity(0.45)).lineLimit(1)
                        }
                    }
                    .padding(.leading, 16)
                    Spacer(minLength: 8)
                    Text(s.edit).font(.outfit(size: 13, weight: .bold)).foregroundColor(Color(hex: 0x0D0D0D))
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(Capsule().fill(Color.white))
                }
                .padding(20)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressableStyle(scale: 0.98))
    }

    private var avatar: some View {
        ZStack {
            if let img = localPfp {
                Image(uiImage: img).resizable().scaledToFill()
            } else if let url = profile.profile?.pfp, !url.isEmpty {
                RemoteImage(url: url) { Color(hex: 0x1A1A1A) }
            } else {
                Color(hex: 0x1A1A1A)
                Text(username.first.map { String($0).uppercased() } ?? "?")
                    .font(.outfit(size: 24, weight: .bold)).foregroundColor(.white.opacity(0.6))
            }
            if uploadingPfp {
                Color.black.opacity(0.5)
                ProgressView().progressViewStyle(.circular).tint(.white)
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white, lineWidth: 2))
        .animation(.easeInOut(duration: 0.25), value: uploadingPfp)
    }

    private func dangerRow(icon: String, label: String, busy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(c.isDark ? Color(hex: 0x2A1416) : Color(hex: 0xFFF0F0))
                    if busy { ProgressView().tint(red).scaleEffect(0.8) }
                    else { Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundColor(red) }
                }
                .frame(width: 36, height: 36)
                Text(label).font(.outfit(size: 15, weight: .semiBold)).foregroundColor(red)
                Spacer()
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .disabled(loggingOut || deleting)
    }

    // MARK: Dialogs

    private var languageDialog: some View {
        TbhDialog(isPresented: $showLanguage) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L.texts.strings.selectLanguage).font(.outfit(size: 18, weight: .bold)).foregroundColor(c.textPrimary)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 2) {
                        ForEach(AppLanguage.allCases) { lang in
                            let selected = lang == L.language
                            Button {
                                Haptics.select()
                                L.setLanguage(lang)
                                withAnimation(.easeOut(duration: 0.2)) { showLanguage = false }
                            } label: {
                                HStack(spacing: 12) {
                                    Text(lang.flag).font(.system(size: 22))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(lang.nativeName).font(.outfit(size: 15, weight: .semiBold)).foregroundColor(c.textPrimary)
                                        Text(lang.displayName).font(.outfit(size: 12)).foregroundColor(c.textTertiary)
                                    }
                                    Spacer()
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundColor(c.textPrimary)
                                            .transition(.scale.combined(with: .opacity))
                                    }
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? c.surfaceVariant : .clear))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PressableStyle(scale: 0.98, haptic: false))
                        }
                    }
                }
                .frame(maxHeight: 380)
                HStack {
                    Spacer()
                    Button(L.texts.strings.cancel) { withAnimation(.easeOut(duration: 0.2)) { showLanguage = false } }
                        .font(.outfit(size: 15, weight: .medium)).foregroundColor(c.textPrimary)
                }
            }
        }
    }

    private var editNameDialog: some View {
        TbhDialog(isPresented: $showEditName) {
            EditUsernameBody(current: username, saving: savingName, error: nameError,
                             onCancel: { withAnimation(.easeOut(duration: 0.2)) { showEditName = false } },
                             onSave: saveName)
        }
    }

    private func confirmDialog(isPresented: Binding<Bool>, title: String, message: String, action: String,
                               onConfirm: @escaping () -> Void) -> some View {
        TbhDialog(isPresented: isPresented) {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.outfit(size: 18, weight: .bold)).foregroundColor(c.textPrimary)
                Text(message).font(.outfit(size: 14)).foregroundColor(c.textSecondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    Spacer()
                    Button(L.texts.strings.cancel) { withAnimation(.easeOut(duration: 0.2)) { isPresented.wrappedValue = false } }
                        .font(.outfit(size: 15)).foregroundColor(c.textSecondary)
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { isPresented.wrappedValue = false }
                        onConfirm()
                    } label: {
                        Text(action).font(.outfit(size: 15, weight: .semiBold)).foregroundColor(.white)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(red))
                    }
                    .buttonStyle(PressableStyle())
                }
                .padding(.top, 8)
            }
        }
    }

    // MARK: Actions

    private func openEditName() {
        nameError = nil
        withAnimation { showEditName = true }
    }

    private func open(_ s: String) {
        if let u = URL(string: s) { UIApplication.shared.open(u) }
    }

    private func saveName(_ name: String) {
        guard !savingName, let uid = SB.currentUserId else { return }
        savingName = true; nameError = nil
        Task {
            let ok = await Backend.updateUsername(uid, name)
            savingName = false
            if ok {
                Haptics.success()
                profile.update { $0.username = name }
                withAnimation(.easeOut(duration: 0.2)) { showEditName = false }
            } else {
                Haptics.error()
                withAnimation { nameError = L.texts.ui.genericError }
            }
        }
    }

    private func uploadPfp(_ data: Data) {
        guard !uploadingPfp, let uid = SB.currentUserId, let img = UIImage(data: data) else { return }
        let square = img.centerSquare()
        guard let jpeg = square.jpegData(compressionQuality: 0.9) else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { localPfp = square }
        uploadingPfp = true; error = nil
        Task {
            let url = await Backend.uploadProfilePicture(userId: uid, jpeg: jpeg)
            uploadingPfp = false
            if let url {
                Haptics.success()
                LocalUserStore.updateCachedPfp(url)
                profile.update { $0.pfp = url }
            } else {
                Haptics.error()
                withAnimation { localPfp = nil; error = L.texts.ui.genericError }
            }
        }
    }

    private func logout() {
        guard !loggingOut else { return }
        loggingOut = true
        Task {
            await Backend.signOut()
            ProfileStore.shared.reset()
            loggingOut = false
            router.go(.auth)
        }
    }

    private func deleteAccount() {
        guard !deleting else { return }
        deleting = true; error = nil
        Task {
            var ok = false
            var sessionExpired = SB.client.auth.currentSession == nil
            if let res = try? await WebAPI.request("api/user/delete") {
                sessionExpired = res.1 == 401
                let body = (try? JSONSerialization.jsonObject(with: res.0)) as? [String: Any]
                ok = res.1 == 200 && (body?["ok"] as? Bool ?? true)
            }
            deleting = false
            if ok {
                Haptics.success()
                await Backend.signOut()
                ProfileStore.shared.reset()
                router.go(.auth)
            } else {
                Haptics.error()
                withAnimation { error = sessionExpired ? DeleteAccountStrings.sessionExpired : L.texts.ui.genericError }
            }
        }
    }
}

// MARK: - Pieces

private struct EditUsernameBody: View {
    let current: String
    let saving: Bool
    let error: String?
    let onCancel: () -> Void
    let onSave: (String) -> Void
    @State private var text: String = ""
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c

    var body: some View {
        let s = L.texts.strings
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let canSave = trimmed.count >= 2 && trimmed != current && !saving
        VStack(alignment: .leading, spacing: 14) {
            Text(s.editUsernameTitle).font(.outfit(size: 18, weight: .bold)).foregroundColor(c.textPrimary)
            HStack(spacing: 2) {
                Text("@").font(.outfit(size: 16, weight: .bold)).foregroundColor(c.textPrimary)
                TextField(s.usernamePlaceholder, text: $text)
                    .font(.outfit(size: 16, weight: .semiBold)).foregroundColor(c.textPrimary)
                    .autocapitalization(.none).disableAutocorrection(true)
                    .onChange(of: text) { if $0.count > 30 { text = String($0.prefix(30)) } }
            }
            .padding(.horizontal, 14).frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.surfaceVariant))
            if let e = error {
                Text(e).font(.outfit(size: 13)).foregroundColor(Color(hex: 0xFF3B30)).transition(.opacity)
            }
            HStack(spacing: 14) {
                Spacer()
                Button(s.cancel, action: onCancel).font(.outfit(size: 15)).foregroundColor(c.textSecondary).disabled(saving)
                Button { if canSave { onSave(trimmed) } } label: {
                    ZStack {
                        Text(s.save).font(.outfit(size: 15, weight: .semiBold)).opacity(saving ? 0 : 1)
                        if saving { ProgressView().tint(c.onPrimaryButton).scaleEffect(0.8) }
                    }
                    .foregroundColor(c.onPrimaryButton)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.primaryButton))
                    .opacity(canSave || saving ? 1 : 0.4)
                }
                .buttonStyle(PressableStyle())
                .disabled(!canSave)
            }
        }
        .onAppear { text = current }
    }
}

private struct SettingsHeader: View {
    let label: String
    @Environment(\.tbh) private var c
    init(_ label: String) { self.label = label }
    var body: some View {
        Text(label.uppercased()).font(.outfit(size: 11, weight: .bold)).foregroundColor(c.textTertiary)
            .tracking(0.8).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6).padding(.vertical, 6)
    }
}

private struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.tbh) private var c
    var body: some View {
        VStack(spacing: 0, content: content)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.surface))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct SettingsDivider: View {
    @Environment(\.tbh) private var c
    var body: some View { Rectangle().fill(c.divider).frame(height: 1).padding(.horizontal, 16) }
}

private struct SettingsRow: View {
    let icon: String
    let label: String
    var sub: String? = nil
    var external = false
    let action: () -> Void
    @Environment(\.tbh) private var c

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundColor(c.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(c.surfaceVariant))
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(.outfit(size: 15, weight: .semiBold)).foregroundColor(c.textPrimary)
                    if let sub, !sub.isEmpty {
                        Text(sub).font(.outfit(size: 12)).foregroundColor(c.textTertiary).lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: external ? "arrow.up.right" : "chevron.right")
                    .font(.system(size: external ? 13 : 14, weight: .semibold)).foregroundColor(c.border)
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
    }
}

private extension View {
    /// Staggered slide-up fade for the settings sections.
    func appear(_ shown: Bool, delay: Double) -> some View {
        self.opacity(shown ? 1 : 0).offset(y: shown ? 0 : 14)
            .animation(.spring(response: 0.55, dampingFraction: 0.85).delay(delay), value: shown)
    }
}

extension UIImage {
    /// Center square crop, used for profile pictures (Android crops 1:1 with uCrop).
    func centerSquare() -> UIImage {
        let side = min(size.width, size.height)
        let format = UIGraphicsImageRendererFormat.default(); format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            draw(at: CGPoint(x: -(size.width - side) / 2, y: -(size.height - side) / 2))
        }
    }
}

/// Delete-account texts, taken from the website's i18n (Android has no delete button).
struct DeleteAccountStrings {
    let deleteAccount: String, deleteAccountQ: String, deleteWarning: String, deleting: String, yesDeleteEverything: String

    /// Shown when the server no longer accepts the session. French and English only for now.
    @MainActor static var sessionExpired: String {
        LanguageManager.shared.language == .french
            ? "Ta session a expiré. Déconnecte-toi, reconnecte-toi, puis réessaie."
            : "Your session expired. Log out, log back in, then try again."
    }

    @MainActor static var current: DeleteAccountStrings {
        switch LanguageManager.shared.language {
        case .french: return .init(deleteAccount: "Supprimer le compte", deleteAccountQ: "Supprimer le compte ?",
            deleteWarning: "Ceci supprimera définitivement ton profil, tes messages et toutes tes données. Ceci ne peut pas être annulé.",
            deleting: "Suppression…", yesDeleteEverything: "Oui, tout supprimer")
        case .spanish: return .init(deleteAccount: "Eliminar cuenta", deleteAccountQ: "¿Eliminar cuenta?",
            deleteWarning: "Esto eliminará permanentemente tu perfil, mensajes y todos tus datos. Esto no se puede deshacer.",
            deleting: "Eliminando…", yesDeleteEverything: "Sí, eliminar todo")
        case .portuguese: return .init(deleteAccount: "Excluir conta", deleteAccountQ: "Excluir conta?",
            deleteWarning: "Isso excluirá permanentemente seu perfil, mensagens e todos os seus dados. Isso não pode ser desfeito.",
            deleting: "Excluindo…", yesDeleteEverything: "Sim, excluir tudo")
        case .german: return .init(deleteAccount: "Konto löschen", deleteAccountQ: "Konto löschen?",
            deleteWarning: "Dies wird dein Profil, Nachrichten und alle deine Daten dauerhaft löschen. Dies kann nicht rückgängig gemacht werden.",
            deleting: "Wird gelöscht…", yesDeleteEverything: "Ja, alles löschen")
        case .russian: return .init(deleteAccount: "Удалить аккаунт", deleteAccountQ: "Удалить аккаунт?",
            deleteWarning: "Это навсегда удалит твой профиль, сообщения и все твои данные. Это нельзя отменить.",
            deleting: "Удаление…", yesDeleteEverything: "Да, удалить всё")
        case .japanese: return .init(deleteAccount: "アカウントを削除", deleteAccountQ: "アカウントを削除しますか？",
            deleteWarning: "これにより、プロフィール、メッセージ、すべてのデータが永久に削除されます。元に戻すことはできません。",
            deleting: "削除中…", yesDeleteEverything: "はい、すべて削除")
        case .chinese: return .init(deleteAccount: "删除账户", deleteAccountQ: "删除账户？",
            deleteWarning: "这将永久删除你的个人资料、消息和所有数据。这无法撤销。",
            deleting: "删除中…", yesDeleteEverything: "是的，全部删除")
        case .taiwanese: return .init(deleteAccount: "刪除帳戶", deleteAccountQ: "刪除帳戶？",
            deleteWarning: "這將永久刪除你的個人資料、訊息和所有資料。此操作無法復原。",
            deleting: "刪除中…", yesDeleteEverything: "是的，全部刪除")
        case .polish: return .init(deleteAccount: "Usuń konto", deleteAccountQ: "Usunąć konto?",
            deleteWarning: "Spowoduje to trwałe usunięcie Twojego profilu, wiadomości i wszystkich danych. Tej operacji nie można cofnąć.",
            deleting: "Usuwanie…", yesDeleteEverything: "Tak, usuń wszystko")
        default: return .init(deleteAccount: "Delete account", deleteAccountQ: "Delete account?",
            deleteWarning: "This will permanently delete your profile, messages, and all your data. This cannot be undone.",
            deleting: "Deleting…", yesDeleteEverything: "Yes, delete everything")
        }
    }
}
