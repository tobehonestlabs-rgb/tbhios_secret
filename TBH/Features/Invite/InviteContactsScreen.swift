import SwiftUI
import Contacts
import MessageUI

/// "Your sender isn't on TBH yet": invite contacts by share sheet, WhatsApp, SMS, story or link
/// (Android InviteContactsPage.kt). Always light, like Android.
struct InviteContactsScreen: View {
    let originalContent: String?
    @EnvironmentObject private var router: AppRouter
    @ObservedObject private var L = LanguageManager.shared
    @ObservedObject private var profile = ProfileStore.shared
    @StateObject private var tutorial = ShareTutorialGate()
    @StateObject private var contactsModel = ContactsModel()
    @State private var query = ""
    @State private var invited: Set<String> = []
    @State private var generatingStory = false
    @State private var appeared = false
    @State private var sms: SMSRequest?

    private let ink = Color(hex: 0x0D0D0D)
    private let line = Color(hex: 0xEBEBEF)
    private let grey = Color(hex: 0x8E8E93)

    private var link: String { profile.link }
    private var shareMessage: String { fmt(L.texts.strings.inviteContactsShareMsg, link) }
    private var filtered: [DeviceContact] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return contactsModel.contacts }
        return contactsModel.contacts.filter { $0.name.lowercased().contains(q) || $0.phone.contains(q) }
    }

    var body: some View {
        let s = L.texts.strings
        ZStack {
            Color(hex: 0xFAFAFC).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    TbhBackButton { router.pop() }
                    Text(s.inviteContactsTitle).font(.outfit(size: 18, weight: .bold)).foregroundColor(ink)
                    Spacer()
                }
                .padding(.horizontal, 16).padding(.vertical, 10)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 16) {
                        heroCard.stagger(appeared, 0)
                        inviteAllButton.stagger(appeared, 1)
                        quickRow.stagger(appeared, 2)
                        contactsHeader.stagger(appeared, 3)
                        contactsBody
                    }
                    .padding(.horizontal, 20).padding(.vertical, 12)
                }
            }
            ShareTutorialHost(gate: tutorial, link: link)
        }
        .environment(\.tbh, .light)
        .preferredColorScheme(.light)
        .sheet(item: $sms) { req in
            MessageComposer(recipients: req.recipients, body: req.body) { sms = nil }.ignoresSafeArea()
        }
        .onAppear {
            contactsModel.loadIfAuthorized()
            withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { appeared = true }
        }
    }

    // MARK: Sections

    private var heroCard: some View {
        let s = L.texts.strings
        return VStack(spacing: 0) {
            Text("🤫").font(.system(size: 26))
                .frame(width: 56, height: 56).background(Circle().fill(ink))
            Text(s.anonymousSenderBadge.uppercased()).font(.outfit(size: 10, weight: .bold)).tracking(1.2)
                .foregroundColor(grey)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xF2F2F5)))
                .padding(.top, 12)
            Text(s.senderNotOnTbhTitle).font(.outfit(size: 20, weight: .extraBold)).foregroundColor(ink)
                .multilineTextAlignment(.center).padding(.top, 10)
            Text(s.senderNotOnTbhSubtitle).font(.outfit(size: 13)).foregroundColor(Color(hex: 0x777777))
                .multilineTextAlignment(.center).lineSpacing(3).padding(.top, 6)
            if let q = originalContent?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
                Text("\"\(q)\"").font(.outfit(size: 14, weight: .medium)).foregroundColor(ink)
                    .multilineTextAlignment(.center).lineLimit(3)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xF7F7F9)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(line, lineWidth: 0.8))
                    .padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(line, lineWidth: 0.8))
        .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }

    private var inviteAllButton: some View {
        Button {
            Backend.markSharing(source: "invite_share_sheet")
            SocialShare.presentSheet(items: [shareMessage])
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .semibold))
                Text(L.texts.strings.inviteAllContacts).font(.outfit(size: 15, weight: .bold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(ink))
            .shadow(color: .black.opacity(0.19), radius: 12, y: 6)
        }
        .buttonStyle(PressableStyle())
    }

    private var quickRow: some View {
        let s = L.texts.strings
        return HStack(spacing: 10) {
            QuickTile(title: s.shareOnWhatsApp, icon: "whatsapp") { shareWhatsApp() }
            QuickTile(title: s.shareViaSms, icon: "message_ic") { openSMS(to: []) }
            QuickTile(title: s.shareInstagramStory, icon: "instagram", loading: generatingStory) { shareStory() }
            QuickTile(title: s.copyMyLink, icon: "link_angled") {
                Backend.markSharing(source: "invite_copy")
                UIPasteboard.general.string = link
                Haptics.success()
                ToastCenter.shared.show(s.copied)
            }
        }
    }

    private var contactsHeader: some View {
        let s = L.texts.strings
        return VStack(spacing: 10) {
            HStack {
                Text(s.contactsListTitle).font(.outfit(size: 17, weight: .bold)).foregroundColor(ink)
                Spacer()
                if !contactsModel.contacts.isEmpty {
                    Text("\(contactsModel.contacts.count)").font(.outfit(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: 0x555555))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(line))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            if contactsModel.authorized {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15)).foregroundColor(grey)
                    TextField(s.searchContactsPlaceholder, text: $query)
                        .font(.outfit(size: 14)).foregroundColor(ink).accentColor(ink)
                        .disableAutocorrection(true)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundColor(grey)
                        }
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(line, lineWidth: 0.8))
                .animation(.easeOut(duration: 0.15), value: query.isEmpty)
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: contactsModel.authorized)
    }

    @ViewBuilder private var contactsBody: some View {
        let s = L.texts.strings
        if !contactsModel.authorized {
            VStack(spacing: 0) {
                Image(systemName: "person.crop.circle").font(.system(size: 22)).foregroundColor(ink)
                    .frame(width: 46, height: 46).background(Circle().fill(Color(hex: 0xF2F2F5)))
                Text(s.allowContactsAccess).font(.outfit(size: 16, weight: .bold)).foregroundColor(ink).padding(.top, 10)
                Text(s.allowContactsAccessDesc).font(.outfit(size: 13)).foregroundColor(Color(hex: 0x777777))
                    .multilineTextAlignment(.center).lineSpacing(2).padding(.top, 4)
                Button { contactsModel.requestAccess() } label: {
                    Text(contactsModel.denied ? s.settings : s.confirm).font(.outfit(size: 14, weight: .bold)).foregroundColor(.white)
                        .padding(.horizontal, 22).padding(.vertical, 10)
                        .background(Capsule().fill(ink))
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 16)
            }
            .frame(maxWidth: .infinity)
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(line, lineWidth: 0.8))
            .stagger(appeared, 4)
        } else if contactsModel.loading {
            ProgressView().tint(ink).scaleEffect(1.2).padding(.vertical, 32)
        } else if filtered.isEmpty {
            Text(s.noContactsFound).font(.outfit(size: 14)).foregroundColor(grey).padding(.vertical, 32)
        } else {
            ForEach(filtered) { contact in
                ContactRow(contact: contact, invited: invited.contains(contact.phone),
                           inviteLabel: s.inviteButton, invitedLabel: s.invitedButton) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { _ = invited.insert(contact.phone) }
                    openSMS(to: [contact.phone])
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    // MARK: Actions

    private func shareWhatsApp() {
        Backend.markSharing(source: "invite_whatsapp")
        let text = shareMessage.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "whatsapp://send?text=\(text)"), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            SocialShare.presentSheet(items: [shareMessage])
        }
    }

    private func openSMS(to recipients: [String]) {
        Backend.markSharing(source: "invite_sms")
        if MFMessageComposeViewController.canSendText() {
            sms = SMSRequest(recipients: recipients, body: shareMessage)
        } else {
            let to = recipients.first?.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
            let body = shareMessage.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            if let url = URL(string: "sms:\(to)&body=\(body)"), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
            } else {
                SocialShare.presentSheet(items: [shareMessage])
            }
        }
    }

    private func shareStory() {
        guard !generatingStory else { return }
        generatingStory = true
        let quote = originalContent?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? L.texts.ui.inviteQuoteFallback
        Task {
            let card = await ShareCards.messageCard(quote, gradient: TbhPalette.messages, userPfp: profile.profile?.pfp)
            generatingStory = false
            tutorial.run(.instagram) { SocialShare.share(card, link: link, to: .instagram) }
        }
    }
}

// MARK: - Contacts

struct DeviceContact: Identifiable, Hashable {
    let id: String
    let name: String
    let phone: String
    var initial: String { name.first(where: { $0.isLetter }).map { String($0).uppercased() } ?? "#" }
}

@MainActor
final class ContactsModel: ObservableObject {
    @Published private(set) var contacts: [DeviceContact] = []
    @Published private(set) var loading = false
    @Published private(set) var authorized = CNContactStore.authorizationStatus(for: .contacts) == .authorized
    @Published private(set) var denied = [.denied, .restricted].contains(CNContactStore.authorizationStatus(for: .contacts))

    func loadIfAuthorized() { if authorized && contacts.isEmpty { load() } }

    func requestAccess() {
        if denied {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            return
        }
        CNContactStore().requestAccess(for: .contacts) { granted, _ in
            Task { @MainActor in
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    self.authorized = granted
                    self.denied = !granted
                }
                if granted { self.load() }
            }
        }
    }

    private func load() {
        loading = true
        Task.detached(priority: .userInitiated) {
            let list = ContactsModel.read()
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.3)) { self.contacts = list; self.loading = false }
            }
        }
    }

    /// One row per unique phone number, sorted by name (Android queryDeviceContacts).
    nonisolated private static func read() -> [DeviceContact] {
        let keys: [CNKeyDescriptor] = [CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
                                       CNContactPhoneNumbersKey as CNKeyDescriptor]
        let req = CNContactFetchRequest(keysToFetch: keys)
        req.sortOrder = .userDefault
        var out: [DeviceContact] = []
        var seen = Set<String>()
        try? CNContactStore().enumerateContacts(with: req) { c, _ in
            let name = (CNContactFormatter.string(from: c, style: .fullName) ?? "").trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return }
            for p in c.phoneNumbers {
                let raw = p.value.stringValue.trimmingCharacters(in: .whitespaces)
                let clean = raw.replacingOccurrences(of: "[\\s\\-()]", with: "", options: .regularExpression)
                if clean.count >= 4, seen.insert(clean).inserted {
                    out.append(DeviceContact(id: c.identifier + clean, name: name, phone: raw))
                }
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

// MARK: - Pieces

private struct QuickTile: View {
    let title: String
    let icon: String
    var loading = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    if loading { ProgressView().tint(Color(hex: 0x0D0D0D)) }
                    else { Image(icon).resizable().scaledToFit().frame(width: 22, height: 22) }
                }
                .frame(height: 22)
                Text(title).font(.outfit(size: 11, weight: .semiBold)).foregroundColor(Color(hex: 0x0D0D0D))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 0.8))
        }
        .buttonStyle(PressableStyle(scale: 0.93))
        .disabled(loading)
    }
}

private struct ContactRow: View {
    let contact: DeviceContact
    let invited: Bool
    let inviteLabel: String
    let invitedLabel: String
    let onInvite: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Text(contact.initial).font(.outfit(size: 15, weight: .bold)).foregroundColor(Color(hex: 0x0D0D0D))
                .frame(width: 40, height: 40).background(Circle().fill(Color(hex: 0xF2F2F5)))
            VStack(alignment: .leading, spacing: 2) {
                Text(contact.name).font(.outfit(size: 15, weight: .semiBold)).foregroundColor(Color(hex: 0x0D0D0D)).lineLimit(1)
                Text(contact.phone).font(.outfit(size: 12)).foregroundColor(Color(hex: 0x8E8E93)).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(action: onInvite) {
                HStack(spacing: 4) {
                    if invited { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).transition(.scale) }
                    Text(invited ? invitedLabel : inviteLabel).font(.outfit(size: 12, weight: .bold))
                }
                .foregroundColor(invited ? Color(hex: 0x555555) : .white)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(Capsule().fill(invited ? Color(hex: 0xEBEBEF) : Color(hex: 0x0D0D0D)))
            }
            .buttonStyle(PressableStyle(scale: 0.9))
            .disabled(invited)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(hex: 0xEBEBEF), lineWidth: 0.8))
    }
}

struct SMSRequest: Identifiable {
    let id = UUID()
    let recipients: [String]
    let body: String
}

/// The system SMS / iMessage composer, prefilled.
struct MessageComposer: UIViewControllerRepresentable {
    let recipients: [String]
    let body: String
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let vc = MFMessageComposeViewController()
        vc.recipients = recipients
        vc.body = body
        vc.messageComposeDelegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: MFMessageComposeViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onFinish) }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(_ f: @escaping () -> Void) { onFinish = f }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            onFinish()
        }
    }
}

private extension View {
    func stagger(_ shown: Bool, _ i: Int) -> some View {
        self.opacity(shown ? 1 : 0).offset(y: shown ? 0 : 18)
            .animation(.spring(response: 0.55, dampingFraction: 0.85).delay(Double(i) * 0.05), value: shown)
    }
}
