import SwiftUI

/// Copy for reporting or blocking someone in a chat.
struct ChatSafetyStrings {
    let report: String, reportChatTitle: String, reportChatMessage: String, reportSent: String, block: String, blockPersonTitle: String, blockPersonMessage: String, senderUnknown: String

    @MainActor static var current: ChatSafetyStrings {
        switch LanguageManager.shared.language {
        case .french: return .init(
            report: "Signaler",
            reportChatTitle: "Signaler cette conversation ?",
            reportChatMessage: "Notre équipe va examiner les derniers messages.",
            reportSent: "Signalement envoyé. Merci de garder TBH sûr.",
            block: "Bloquer",
            blockPersonTitle: "Bloquer cette personne ?",
            blockPersonMessage: "La conversation disparaîtra et elle ne pourra plus t'écrire.",
            senderUnknown: "Cet expéditeur ne peut pas être identifié, donc il ne peut pas être bloqué. Tu peux quand même signaler le message.")
        case .spanish: return .init(
            report: "Reportar",
            reportChatTitle: "¿Reportar esta conversación?",
            reportChatMessage: "Nuestro equipo revisará los últimos mensajes.",
            reportSent: "Reporte enviado. Gracias por mantener TBH seguro.",
            block: "Bloquear",
            blockPersonTitle: "¿Bloquear a esta persona?",
            blockPersonMessage: "La conversación desaparecerá y ya no podrá escribirte.",
            senderUnknown: "No se puede identificar a este remitente, así que no se puede bloquear. Aun así puedes reportar el mensaje.")
        case .portuguese: return .init(
            report: "Denunciar",
            reportChatTitle: "Denunciar esta conversa?",
            reportChatMessage: "Nossa equipe vai analisar as últimas mensagens.",
            reportSent: "Denúncia enviada. Obrigado por manter o TBH seguro.",
            block: "Bloquear",
            blockPersonTitle: "Bloquear esta pessoa?",
            blockPersonMessage: "A conversa vai desaparecer e ela não poderá mais escrever para você.",
            senderUnknown: "Não é possível identificar este remetente, então ele não pode ser bloqueado. Você ainda pode denunciar a mensagem.")
        case .german: return .init(
            report: "Melden",
            reportChatTitle: "Diese Unterhaltung melden?",
            reportChatMessage: "Unser Team wird die letzten Nachrichten prüfen.",
            reportSent: "Meldung gesendet. Danke, dass du TBH sicher hältst.",
            block: "Blockieren",
            blockPersonTitle: "Diese Person blockieren?",
            blockPersonMessage: "Die Unterhaltung verschwindet und sie kann dir nicht mehr schreiben.",
            senderUnknown: "Dieser Absender kann nicht erkannt und daher nicht blockiert werden. Du kannst die Nachricht trotzdem melden.")
        case .russian: return .init(
            report: "Пожаловаться",
            reportChatTitle: "Пожаловаться на этот чат?",
            reportChatMessage: "Наша команда проверит последние сообщения.",
            reportSent: "Жалоба отправлена. Спасибо, что помогаешь TBH быть безопасным.",
            block: "Заблокировать",
            blockPersonTitle: "Заблокировать этого человека?",
            blockPersonMessage: "Чат исчезнет, и он больше не сможет тебе писать.",
            senderUnknown: "Этого отправителя невозможно определить, поэтому его нельзя заблокировать. Но на сообщение можно пожаловаться.")
        case .polish: return .init(
            report: "Zgłoś",
            reportChatTitle: "Zgłosić tę rozmowę?",
            reportChatMessage: "Nasz zespół sprawdzi ostatnie wiadomości.",
            reportSent: "Zgłoszenie wysłane. Dzięki, że dbasz o bezpieczeństwo TBH.",
            block: "Zablokuj",
            blockPersonTitle: "Zablokować tę osobę?",
            blockPersonMessage: "Rozmowa zniknie, a ta osoba nie będzie mogła już do ciebie pisać.",
            senderUnknown: "Nie można zidentyfikować tego nadawcy, więc nie można go zablokować. Nadal możesz zgłosić wiadomość.")
        case .chinese: return .init(
            report: "举报",
            reportChatTitle: "举报这个对话？",
            reportChatMessage: "我们的团队会审核最近的消息。",
            reportSent: "举报已发送。感谢你让 TBH 更安全。",
            block: "屏蔽",
            blockPersonTitle: "屏蔽此人？",
            blockPersonMessage: "对话将消失，对方无法再给你发消息。",
            senderUnknown: "无法识别这位发送者，因此无法屏蔽。你仍然可以举报这条消息。")
        case .taiwanese: return .init(
            report: "檢舉",
            reportChatTitle: "檢舉這個對話？",
            reportChatMessage: "我們的團隊會審核最近的訊息。",
            reportSent: "檢舉已送出。謝謝你讓 TBH 更安全。",
            block: "封鎖",
            blockPersonTitle: "封鎖此人？",
            blockPersonMessage: "對話將會消失，對方無法再傳訊息給你。",
            senderUnknown: "無法識別這位傳送者，因此無法封鎖。你仍然可以檢舉這則訊息。")
        case .japanese: return .init(
            report: "報告する",
            reportChatTitle: "この会話を報告しますか？",
            reportChatMessage: "チームが最近のメッセージを確認します。",
            reportSent: "報告を送信しました。TBHを安全に保つご協力ありがとうございます。",
            block: "ブロックする",
            blockPersonTitle: "この相手をブロックしますか？",
            blockPersonMessage: "会話は表示されなくなり、相手はメッセージを送れなくなります。",
            senderUnknown: "この送信者は特定できないため、ブロックできません。メッセージの報告はできます。")
        default: return .init(
            report: "Report",
            reportChatTitle: "Report this conversation?",
            reportChatMessage: "Our team will review the latest messages.",
            reportSent: "Report sent. Thank you for keeping TBH safe.",
            block: "Block",
            blockPersonTitle: "Block this person?",
            blockPersonMessage: "The conversation will disappear and they will no longer be able to write to you.",
            senderUnknown: "This sender can't be identified, so they can't be blocked. You can still report the message.")
        }
    }
}

enum ChatSafetyAction { case report, block }

/// Asks before reporting or blocking the other person of a chat, then does it.
/// It only says it worked when the server confirmed it.
struct ChatSafetyDialog: View {
    let conversationId: String
    @Binding var action: ChatSafetyAction?
    var onBlocked: () -> Void = {}
    @ObservedObject private var L = LanguageManager.shared

    var body: some View {
        let t = ChatSafetyStrings.current
        TbhDialog(isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } })) {
            if let current = action {
                let reporting = current == .report
                ConfirmBody(title: reporting ? t.reportChatTitle : t.blockPersonTitle,
                            message: reporting ? t.reportChatMessage : t.blockPersonMessage,
                            confirm: reporting ? t.report : t.block,
                            cancel: L.texts.strings.cancel,
                            onCancel: { action = nil }) {
                    action = nil
                    run(current)
                }
            }
        }
    }

    private func run(_ action: ChatSafetyAction) {
        let id = conversationId
        Task {
            let ok: Bool
            switch action {
            case .report: ok = await Backend.reportConversation(id)
            case .block: ok = await Backend.blockConversation(id)
            }
            guard ok else {
                ToastCenter.shared.show(L.texts.chat.actionFailed, error: true)
                return
            }
            Haptics.success()
            switch action {
            case .report:
                ToastCenter.shared.show(ChatSafetyStrings.current.reportSent)
            case .block:
                ToastCenter.shared.show(L.texts.strings.blockSuccess)
                ConversationListStore.shared.removeBlocked(id)
                onBlocked()
            }
        }
    }
}
