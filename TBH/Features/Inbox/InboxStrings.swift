import Foundation

/// Inbox share prompt copy (Android InboxShareStrings). Other languages fall back to English.
struct InboxShareStrings {
    let title, body, shareButton, copyLink, copied: String

    static func get(_ lang: AppLanguage) -> InboxShareStrings {
        switch lang {
        case .french: return .init(title: "Pas encore de messages",
            body: "On ne peut t'écrire qu'avec ton lien. Mets-le en story pour que tes amis t'écrivent anonymement.",
            shareButton: "Partager mon lien", copyLink: "Copier mon lien", copied: "Lien copié")
        case .spanish: return .init(title: "Aún no hay mensajes",
            body: "Solo pueden escribirte si tienen tu enlace. Ponlo en tu historia para que tus amigos te escriban en anónimo.",
            shareButton: "Compartir mi enlace", copyLink: "Copiar mi enlace", copied: "Enlace copiado")
        case .portuguese: return .init(title: "Ainda sem mensagens",
            body: "Só podem te escrever se tiverem seu link. Coloque no seu story para seus amigos te mandarem mensagens anônimas.",
            shareButton: "Compartilhar meu link", copyLink: "Copiar meu link", copied: "Link copiado")
        case .german: return .init(title: "Noch keine Nachrichten",
            body: "Man kann dir nur über deinen Link schreiben. Teile ihn in deiner Story, damit deine Freunde dir anonym schreiben können.",
            shareButton: "Meinen Link teilen", copyLink: "Meinen Link kopieren", copied: "Link kopiert")
        default: return .init(title: "No messages yet",
            body: "People can only write to you once they have your link. Post it on your story so your friends can write to you anonymously.",
            shareButton: "Share my link", copyLink: "Copy my link", copied: "Link copied")
        }
    }
}

/// The automatic welcome message sent to new accounts: not a real anonymous message.
let welcomeMessagePrefix = "Welcome to TBH"

/// Reply screen copy (Android ReplyUiStrings).
struct ReplyUiStrings {
    let howDoYouReply, replyInStory, replyInStorySub, chatAnonymously, chatAnonymouslySub: String
    let shareWithoutReplying, storyPublicNote, livePreview, shareTo, other: String
    var shareChatTitle = "Share this chat"
    var hideMyMessages = "Hide my messages"
    var selectedCount = "%d selected"
    var cardFull = "The card is full: the oldest message was unchecked"

    static func get(_ lang: AppLanguage) -> ReplyUiStrings {
        switch lang {
        case .french: return .init(howDoYouReply: "Comment tu réponds ?", replyInStory: "Répondre en story",
            replyInStorySub: "Public · tout le monde voit ta réponse", chatAnonymously: "Discuter anonymement",
            chatAnonymouslySub: "Privé · juste toi et cette personne", shareWithoutReplying: "Partager sans répondre",
            storyPublicNote: "Ta réponse sera publiée sur ta story", livePreview: "Aperçu en direct",
            shareTo: "Partager sur", other: "Autre", shareChatTitle: "Partager ce chat",
            hideMyMessages: "Masquer mes messages", selectedCount: "%d sélectionnés",
            cardFull: "La carte est pleine : le plus ancien a été décoché")
        case .spanish: return .init(howDoYouReply: "¿Cómo respondes?", replyInStory: "Responder en historia",
            replyInStorySub: "Público · todos ven tu respuesta", chatAnonymously: "Chatear en anónimo",
            chatAnonymouslySub: "Privado · solo tú y esa persona", shareWithoutReplying: "Compartir sin responder",
            storyPublicNote: "Tu respuesta se publicará en tu historia", livePreview: "Vista previa",
            shareTo: "Compartir en", other: "Otro", shareChatTitle: "Compartir este chat",
            hideMyMessages: "Ocultar mis mensajes", selectedCount: "%d seleccionados",
            cardFull: "La tarjeta está llena: se desmarcó el más antiguo")
        case .portuguese: return .init(howDoYouReply: "Como você responde?", replyInStory: "Responder no story",
            replyInStorySub: "Público · todos veem sua resposta", chatAnonymously: "Conversar anonimamente",
            chatAnonymouslySub: "Privado · só você e essa pessoa", shareWithoutReplying: "Compartilhar sem responder",
            storyPublicNote: "Sua resposta será publicada no seu story", livePreview: "Prévia ao vivo",
            shareTo: "Compartilhar no", other: "Outro", shareChatTitle: "Compartilhar este chat",
            hideMyMessages: "Ocultar minhas mensagens", selectedCount: "%d selecionadas",
            cardFull: "O card está cheio: a mais antiga foi desmarcada")
        case .german: return .init(howDoYouReply: "Wie antwortest du?", replyInStory: "In der Story antworten",
            replyInStorySub: "Öffentlich · alle sehen deine Antwort", chatAnonymously: "Anonym chatten",
            chatAnonymouslySub: "Privat · nur du und diese Person", shareWithoutReplying: "Teilen ohne zu antworten",
            storyPublicNote: "Deine Antwort wird in deiner Story gepostet", livePreview: "Live-Vorschau",
            shareTo: "Teilen auf", other: "Andere", shareChatTitle: "Diesen Chat teilen",
            hideMyMessages: "Meine Nachrichten ausblenden", selectedCount: "%d ausgewählt",
            cardFull: "Die Karte ist voll: die älteste wurde abgewählt")
        case .polish: return .init(howDoYouReply: "Jak odpowiadasz?", replyInStory: "Odpowiedz w relacji",
            replyInStorySub: "Publicznie · wszyscy widzą odpowiedź", chatAnonymously: "Pisz anonimowo",
            chatAnonymouslySub: "Prywatnie · tylko ty i ta osoba", shareWithoutReplying: "Udostępnij bez odpowiedzi",
            storyPublicNote: "Twoja odpowiedź trafi do twojej relacji", livePreview: "Podgląd na żywo",
            shareTo: "Udostępnij na", other: "Inne", shareChatTitle: "Udostępnij ten czat",
            hideMyMessages: "Ukryj moje wiadomości", selectedCount: "Wybrano: %d",
            cardFull: "Karta jest pełna: odznaczono najstarszą")
        case .russian: return .init(howDoYouReply: "Как ответишь?", replyInStory: "Ответить в истории",
            replyInStorySub: "Публично · ответ видят все", chatAnonymously: "Анонимный чат",
            chatAnonymouslySub: "Лично · только ты и этот человек", shareWithoutReplying: "Поделиться без ответа",
            storyPublicNote: "Твой ответ появится в твоей истории", livePreview: "Предпросмотр",
            shareTo: "Поделиться в", other: "Другое", shareChatTitle: "Поделиться этим чатом",
            hideMyMessages: "Скрыть мои сообщения", selectedCount: "Выбрано: %d",
            cardFull: "Карточка заполнена: самое старое снято")
        case .chinese: return .init(howDoYouReply: "你想怎么回复？", replyInStory: "在快拍中回复",
            replyInStorySub: "公开 · 所有人都能看到", chatAnonymously: "匿名聊天",
            chatAnonymouslySub: "私密 · 只有你和 TA", shareWithoutReplying: "直接分享，不回复",
            storyPublicNote: "你的回复会发布到你的快拍", livePreview: "实时预览",
            shareTo: "分享到", other: "其他", shareChatTitle: "分享这段聊天",
            hideMyMessages: "隐藏我的消息", selectedCount: "已选 %d 条", cardFull: "卡片已满：已取消最早的一条")
        case .taiwanese: return .init(howDoYouReply: "你想怎麼回覆？", replyInStory: "在限動中回覆",
            replyInStorySub: "公開 · 所有人都看得到", chatAnonymously: "匿名聊天",
            chatAnonymouslySub: "私密 · 只有你和對方", shareWithoutReplying: "直接分享，不回覆",
            storyPublicNote: "你的回覆會發布到你的限動", livePreview: "即時預覽",
            shareTo: "分享到", other: "其他", shareChatTitle: "分享這段聊天",
            hideMyMessages: "隱藏我的訊息", selectedCount: "已選 %d 則", cardFull: "卡片已滿：已取消最早的一則")
        case .japanese: return .init(howDoYouReply: "どう返信する？", replyInStory: "ストーリーで返信",
            replyInStorySub: "公開 · みんなに見える", chatAnonymously: "匿名でチャット",
            chatAnonymouslySub: "非公開 · あなたと相手だけ", shareWithoutReplying: "返信せずにシェア",
            storyPublicNote: "返信はあなたのストーリーに投稿されます", livePreview: "ライブプレビュー",
            shareTo: "シェア先", other: "その他", shareChatTitle: "このチャットをシェア",
            hideMyMessages: "自分のメッセージを隠す", selectedCount: "%d 件選択中",
            cardFull: "カードがいっぱい：一番古いものを外しました")
        default: return .init(howDoYouReply: "How do you reply?", replyInStory: "Reply in story",
            replyInStorySub: "Public · everyone sees your reply", chatAnonymously: "Chat anonymously",
            chatAnonymouslySub: "Private · just you and them", shareWithoutReplying: "Share without replying",
            storyPublicNote: "Your reply will be posted on your story", livePreview: "Live preview",
            shareTo: "Share to", other: "Other")
        }
    }
}

// MARK: - Time formatting (Android timeAgo / formatSentTime / formatSenderLanguage)

func appLocale() -> Locale {
    let code = UserDefaults.standard.string(forKey: "tbh_selected_language") ?? AppLanguage.system.rawValue
    return Locale(identifier: code == "tw" ? "zh-TW" : code)
}

/// Android keeps these short labels in French whatever the language; same here for parity.
func timeAgo(_ iso: String?) -> String {
    guard let d = ISODate.parse(iso) else { return "maintenant" }
    let s = max(0, Int(Date().timeIntervalSince(d)))
    let m = s / 60, h = s / 3600, days = s / 86400
    if days > 30 { return "\(days / 30) mois" }
    if days > 6 { return "\(days / 7) sem" }
    if days > 0 { return "\(days)j" }
    if h > 0 { return "\(h)h" }
    if m > 0 { return "\(m)min" }
    if s > 5 { return "\(s)s" }
    return "maintenant"
}

/// "Tuesday 2 December · 23:42" in the app language and local time zone.
func formatSentTime(_ iso: String?) -> String? {
    guard let d = ISODate.parse(iso) else { return nil }
    let f = DateFormatter()
    f.locale = appLocale()
    f.dateFormat = "EEEE d MMMM · HH:mm"
    let s = f.string(from: d)
    return s.prefix(1).uppercased() + s.dropFirst()
}

/// "Spanish (Mexico)" in the app language for a tag like "es-MX".
func formatSenderLanguage(_ tag: String?) -> String? {
    guard let clean = tag?.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: "-"),
          !clean.isEmpty else { return nil }
    guard let name = appLocale().localizedString(forIdentifier: clean), !name.isEmpty else { return nil }
    return name.prefix(1).uppercased() + name.dropFirst()
}
