import Foundation

/// Copy for making, sending and collecting stickers. Same texts as Android StickerText.kt.
struct StickerText {
    let sticker: String
    let myStickers: String
    let create: String
    let empty: String
    let removeBackground: String
    let outline: String
    let textHint: String
    let moveHint: String
    let save: String
    let addToMine: String
    let added: String
    let removeTitle: String
    let removeMessage: String
    let remove: String
    let cutoutFailed: String
    let limitReached: String

    @MainActor static var current: StickerText { of(LanguageManager.shared.language) }

    static func of(_ language: AppLanguage) -> StickerText {
        switch language {
        case .english: return StickerText(
            sticker: "Sticker",
            myStickers: "My stickers",
            create: "Create",
            empty: "Turn one of your photos into a sticker.",
            removeBackground: "Remove background",
            outline: "White outline",
            textHint: "Add text",
            moveHint: "Drag and pinch to adjust",
            save: "Save",
            addToMine: "Add to my stickers",
            added: "Added to your stickers",
            removeTitle: "Remove this sticker?",
            removeMessage: "It leaves your collection. Messages you already sent keep it.",
            remove: "Remove",
            cutoutFailed: "The background could not be removed. The whole photo is used.",
            limitReached: "Your collection is full. Remove a sticker first.")
        case .french: return StickerText(
            sticker: "Sticker",
            myStickers: "Mes stickers",
            create: "Créer",
            empty: "Transforme une de tes photos en sticker.",
            removeBackground: "Enlever le fond",
            outline: "Contour blanc",
            textHint: "Ajouter un texte",
            moveHint: "Glisse et pince pour ajuster",
            save: "Enregistrer",
            addToMine: "Ajouter à mes stickers",
            added: "Ajouté à tes stickers",
            removeTitle: "Retirer ce sticker ?",
            removeMessage: "Il quitte ta collection. Les messages déjà envoyés le gardent.",
            remove: "Retirer",
            cutoutFailed: "Impossible d'enlever le fond. La photo entière est utilisée.",
            limitReached: "Ta collection est pleine. Retire d'abord un sticker.")
        case .spanish: return StickerText(
            sticker: "Sticker",
            myStickers: "Mis stickers",
            create: "Crear",
            empty: "Convierte una de tus fotos en un sticker.",
            removeBackground: "Quitar el fondo",
            outline: "Contorno blanco",
            textHint: "Añadir texto",
            moveHint: "Arrastra y pellizca para ajustar",
            save: "Guardar",
            addToMine: "Añadir a mis stickers",
            added: "Añadido a tus stickers",
            removeTitle: "¿Quitar este sticker?",
            removeMessage: "Sale de tu colección. Los mensajes ya enviados lo conservan.",
            remove: "Quitar",
            cutoutFailed: "No se pudo quitar el fondo. Se usa la foto completa.",
            limitReached: "Tu colección está llena. Quita un sticker primero.")
        case .portuguese: return StickerText(
            sticker: "Figurinha",
            myStickers: "Minhas figurinhas",
            create: "Criar",
            empty: "Transforme uma das suas fotos em figurinha.",
            removeBackground: "Remover o fundo",
            outline: "Contorno branco",
            textHint: "Adicionar texto",
            moveHint: "Arraste e aproxime para ajustar",
            save: "Salvar",
            addToMine: "Adicionar às minhas figurinhas",
            added: "Adicionada às suas figurinhas",
            removeTitle: "Remover esta figurinha?",
            removeMessage: "Ela sai da sua coleção. As mensagens já enviadas continuam com ela.",
            remove: "Remover",
            cutoutFailed: "Não foi possível remover o fundo. A foto inteira será usada.",
            limitReached: "Sua coleção está cheia. Remova uma figurinha primeiro.")
        case .german: return StickerText(
            sticker: "Sticker",
            myStickers: "Meine Sticker",
            create: "Erstellen",
            empty: "Mach aus einem deiner Fotos einen Sticker.",
            removeBackground: "Hintergrund entfernen",
            outline: "Weißer Rand",
            textHint: "Text hinzufügen",
            moveHint: "Zum Anpassen ziehen und zoomen",
            save: "Speichern",
            addToMine: "Zu meinen Stickern hinzufügen",
            added: "Zu deinen Stickern hinzugefügt",
            removeTitle: "Diesen Sticker entfernen?",
            removeMessage: "Er verschwindet aus deiner Sammlung. Bereits gesendete Nachrichten behalten ihn.",
            remove: "Entfernen",
            cutoutFailed: "Der Hintergrund konnte nicht entfernt werden. Das ganze Foto wird verwendet.",
            limitReached: "Deine Sammlung ist voll. Entferne zuerst einen Sticker.")
        case .russian: return StickerText(
            sticker: "Стикер",
            myStickers: "Мои стикеры",
            create: "Создать",
            empty: "Преврати своё фото в стикер.",
            removeBackground: "Убрать фон",
            outline: "Белый контур",
            textHint: "Добавить текст",
            moveHint: "Двигай и масштабируй пальцами",
            save: "Сохранить",
            addToMine: "Добавить в мои стикеры",
            added: "Добавлено в твои стикеры",
            removeTitle: "Убрать этот стикер?",
            removeMessage: "Он исчезнет из коллекции. В отправленных сообщениях он останется.",
            remove: "Убрать",
            cutoutFailed: "Не удалось убрать фон. Используется всё фото.",
            limitReached: "Коллекция заполнена. Сначала убери один стикер.")
        case .polish: return StickerText(
            sticker: "Naklejka",
            myStickers: "Moje naklejki",
            create: "Utwórz",
            empty: "Zmień swoje zdjęcie w naklejkę.",
            removeBackground: "Usuń tło",
            outline: "Biały kontur",
            textHint: "Dodaj tekst",
            moveHint: "Przeciągnij i uszczypnij, aby dopasować",
            save: "Zapisz",
            addToMine: "Dodaj do moich naklejek",
            added: "Dodano do twoich naklejek",
            removeTitle: "Usunąć tę naklejkę?",
            removeMessage: "Zniknie z twojej kolekcji. Wysłane wiadomości ją zachowają.",
            remove: "Usuń",
            cutoutFailed: "Nie udało się usunąć tła. Użyto całego zdjęcia.",
            limitReached: "Kolekcja jest pełna. Najpierw usuń naklejkę.")
        case .chinese: return StickerText(
            sticker: "贴纸",
            myStickers: "我的贴纸",
            create: "制作",
            empty: "把你的照片变成贴纸。",
            removeBackground: "去除背景",
            outline: "白色描边",
            textHint: "添加文字",
            moveHint: "拖动和双指缩放来调整",
            save: "保存",
            addToMine: "添加到我的贴纸",
            added: "已添加到你的贴纸",
            removeTitle: "移除这张贴纸？",
            removeMessage: "它将从你的收藏中移除，已发送的消息会保留它。",
            remove: "移除",
            cutoutFailed: "无法去除背景，将使用整张照片。",
            limitReached: "你的收藏已满，请先移除一张贴纸。")
        case .taiwanese: return StickerText(
            sticker: "貼圖",
            myStickers: "我的貼圖",
            create: "製作",
            empty: "把你的照片變成貼圖。",
            removeBackground: "去除背景",
            outline: "白色外框",
            textHint: "新增文字",
            moveHint: "拖曳和雙指縮放來調整",
            save: "儲存",
            addToMine: "加入我的貼圖",
            added: "已加入你的貼圖",
            removeTitle: "移除這張貼圖？",
            removeMessage: "它會從你的收藏中移除，已傳送的訊息會保留它。",
            remove: "移除",
            cutoutFailed: "無法去除背景，將使用整張照片。",
            limitReached: "你的收藏已滿，請先移除一張貼圖。")
        case .japanese: return StickerText(
            sticker: "ステッカー",
            myStickers: "マイステッカー",
            create: "作成",
            empty: "自分の写真をステッカーにしよう。",
            removeBackground: "背景を消す",
            outline: "白いフチ",
            textHint: "文字を追加",
            moveHint: "ドラッグとピンチで調整",
            save: "保存",
            addToMine: "マイステッカーに追加",
            added: "マイステッカーに追加しました",
            removeTitle: "このステッカーを削除しますか？",
            removeMessage: "コレクションから削除されます。送信済みのメッセージには残ります。",
            remove: "削除",
            cutoutFailed: "背景を消せませんでした。写真全体を使います。",
            limitReached: "コレクションがいっぱいです。先にステッカーを削除してください。")
        }
    }
}
