import Foundation

/// 앱 언어. 시스템 언어와 상관없이 설정에서 고르고, 기본은 한국어.
enum AppLanguage: String, CaseIterable, Identifiable {
    case korean = "ko"
    case english = "en"
    case chinese = "zh-Hans"
    case japanese = "ja"

    var id: String { rawValue }

    /// 언어 이름은 그 언어로 적는다(어떤 언어를 쓰고 있어도 알아보게).
    var displayName: String {
        switch self {
        case .korean: "한국어"
        case .english: "English"
        case .chinese: "中文（简体）"
        case .japanese: "日本語"
        }
    }

    var locale: Locale {
        switch self {
        case .korean: Locale(identifier: "ko_KR")
        case .english: Locale(identifier: "en_US")
        case .chinese: Locale(identifier: "zh_Hans_CN")
        case .japanese: Locale(identifier: "ja_JP")
        }
    }

    /// 머리줄 날짜 형식.
    var longDateFormat: String {
        switch self {
        case .korean: "M월 d일 (E)"
        case .english: "EEE, MMM d"
        case .chinese, .japanese: "M月d日 (E)"
        }
    }

    /// 마감 칩의 짧은 날짜 형식.
    var shortDateFormat: String {
        switch self {
        case .korean, .chinese, .japanese: "M/d (E)"
        case .english: "EEE M/d"
        }
    }

    /// 마지막 동기화 시각 형식.
    var dateTimeFormat: String {
        switch self {
        case .korean: "M월 d일 a h:mm"
        case .english: "MMM d, h:mm a"
        case .chinese: "M月d日 ah:mm"
        case .japanese: "M月d日 H:mm"
        }
    }
}

/// 지금 고른 언어. 바꾸면 화면 전체를 다시 그린다(RootView의 `.id`).
enum Loc {
    nonisolated(unsafe) static var current: AppLanguage = .korean
}

/// 한국어 원문을 키로 번역을 찾는다. 표에 없으면 원문 그대로.
func L(_ korean: String) -> String {
    let lang = Loc.current
    guard lang != .korean, let row = Translations.table[korean] else { return korean }
    switch lang {
    case .korean: return korean
    case .english: return row.en
    case .chinese: return row.zh
    case .japanese: return row.ja
    }
}

/// `%d`·`%@` 자리를 채운다.
func L(_ korean: String, _ args: CVarArg...) -> String {
    String(format: L(korean), locale: Loc.current.locale, arguments: args)
}

private enum Translations {
    struct Row {
        let en: String
        let zh: String
        let ja: String
    }

    static let table: [String: Row] = [
        // 연결 화면
        "불렛저널": Row(en: "Bullet Journal", zh: "子弹笔记", ja: "バレットジャーナル"),
        "Dropbox에 연결하면 맥과 같은 오늘 목록을 보고, 체크하고, 받은편지함에 할 일을 넣을 수 있어요.": Row(
            en: "Connect Dropbox to see the same Today list as your Mac, check items off, and add to-dos to the Inbox.",
            zh: "连接 Dropbox 后，可以查看与 Mac 相同的今日列表、勾选完成，并把待办加入收件箱。",
            ja: "Dropbox に接続すると、Mac と同じ今日のリストを見たり、チェックしたり、受信箱にタスクを追加したりできます。"
        ),
        "Dropbox 연결": Row(en: "Connect Dropbox", zh: "连接 Dropbox", ja: "Dropbox に接続"),
        "연결 중…": Row(en: "Connecting…", zh: "正在连接…", ja: "接続中…"),
        "Dropbox에 연결하지 못했어요": Row(en: "Couldn't connect to Dropbox", zh: "无法连接 Dropbox", ja: "Dropbox に接続できませんでした"),

        // 오늘 화면
        "할 일": Row(en: "To-dos", zh: "待办", ja: "タスク"),
        "오늘": Row(en: "Today", zh: "今天", ja: "今日"),
        "정리 전": Row(en: "Not reviewed", zh: "未整理", ja: "整理前"),
        "맥에서 아직 오늘 아침 정리를 안 했어요. 마지막 목록을 보여 줘요.": Row(
            en: "Today's morning review hasn't been done on the Mac yet. Showing the last list.",
            zh: "Mac 上还没有完成今天的晨间整理，显示的是上一份列表。",
            ja: "Mac でまだ今朝の整理をしていません。最後のリストを表示しています。"
        ),
        "남음": Row(en: "Left", zh: "剩余", ja: "残り"),
        "완료": Row(en: "Done", zh: "完成", ja: "完了"),
        "받은편지함": Row(en: "Inbox", zh: "收件箱", ja: "受信箱"),
        "받은편지함에 할 일 추가": Row(en: "Add a to-do to the Inbox", zh: "向收件箱添加待办", ja: "受信箱にタスクを追加"),
        "추가": Row(en: "Add", zh: "添加", ja: "追加"),
        "아직 날짜 파일이 없어요. 맥에서 아침 정리를 하면 생겨요.": Row(
            en: "No day file yet. It appears after the morning review on the Mac.",
            zh: "还没有日期文件。在 Mac 上完成晨间整理后就会生成。",
            ja: "まだ日付ファイルがありません。Mac で朝の整理をすると作成されます。"
        ),
        "불러오는 중이에요…": Row(en: "Loading…", zh: "正在加载…", ja: "読み込み中…"),
        "할 일이 없어요.": Row(en: "Nothing to do.", zh: "没有待办。", ja: "タスクはありません。"),
        "모두 끝냈어요!": Row(en: "All done!", zh: "全部完成！", ja: "すべて完了！"),
        "완료됨 %d": Row(en: "Completed %d", zh: "已完成 %d", ja: "完了済み %d"),
        "받은편지함 %d": Row(en: "Inbox %d", zh: "收件箱 %d", ja: "受信箱 %d"),
        "맥의 아침 정리 때 처리돼요": Row(en: "Handled during the morning review on the Mac", zh: "会在 Mac 的晨间整理中处理", ja: "Mac の朝の整理で処理されます"),

        // 마감 날짜
        "마감 날짜": Row(en: "Due date", zh: "截止日期", ja: "締め切り"),
        "마감 없음 (ASAP)": Row(en: "No due date (ASAP)", zh: "无截止日期（尽快）", ja: "締め切りなし（ASAP）"),
        "ASAP": Row(en: "ASAP", zh: "尽快", ja: "ASAP"),
        "내일": Row(en: "Tomorrow", zh: "明天", ja: "明日"),
        "다음 주": Row(en: "Next week", zh: "下周", ja: "来週"),
        "D-%d": Row(en: "in %dd", zh: "还剩 %d 天", ja: "あと%d日"),
        "%d일 지남": Row(en: "%dd overdue", zh: "逾期 %d 天", ja: "%d日超過"),
        "닫기": Row(en: "Close", zh: "关闭", ja: "閉じる"),

        // 동기화 상태
        "동기화 중…": Row(en: "Syncing…", zh: "正在同步…", ja: "同期中…"),
        "동기화됨": Row(en: "Synced", zh: "已同步", ja: "同期済み"),
        "오프라인이에요. 연결되면 보낼게요.": Row(en: "Offline. Changes will be sent when you're back online.", zh: "当前离线，联网后会发送。", ja: "オフラインです。接続したら送信します。"),
        "Dropbox 연결이 끊겼어요. 다시 연결해 주세요.": Row(en: "Disconnected from Dropbox. Please reconnect.", zh: "Dropbox 连接已断开，请重新连接。", ja: "Dropbox との接続が切れました。再接続してください。"),
        "다른 기기와 동시에 고쳐서 합치지 못했어요": Row(en: "Couldn't merge changes made on another device at the same time", zh: "与其他设备同时修改，无法合并", ja: "他の端末と同時に編集したため統合できませんでした"),
        "요청이 많아 잠시 쉬어요": Row(en: "Too many requests. Pausing for a moment", zh: "请求过多，稍候再试", ja: "リクエストが多いため少し待ちます"),
        "동기화 문제: %@": Row(en: "Sync problem: %@", zh: "同步问题：%@", ja: "同期の問題：%@"),
        "파일을 저장하지 못했어요: %@": Row(en: "Couldn't save the file: %@", zh: "无法保存文件：%@", ja: "ファイルを保存できませんでした：%@"),
        "다시 연결": Row(en: "Reconnect", zh: "重新连接", ja: "再接続"),

        // 설정
        "설정": Row(en: "Settings", zh: "设置", ja: "設定"),
        "일반": Row(en: "General", zh: "通用", ja: "一般"),
        "언어": Row(en: "Language", zh: "语言", ja: "言語"),
        "하루 시작 시각": Row(en: "Day starts at", zh: "每天开始时间", ja: "1日の開始時刻"),
        "이 시각에 새 날이 시작돼요. 맥·폰이 Dropbox로 함께 써요.": Row(
            en: "A new day begins at this time. Shared with the Mac and Android via Dropbox.",
            zh: "在此时间开始新的一天。通过 Dropbox 与 Mac 和手机共用。",
            ja: "この時刻に新しい1日が始まります。Mac・スマホと Dropbox で共有します。"
        ),
        "상태": Row(en: "Status", zh: "状态", ja: "状態"),
        "연결됨": Row(en: "Connected", zh: "已连接", ja: "接続済み"),
        "문제 있음": Row(en: "Problem", zh: "有问题", ja: "問題あり"),
        "폴더": Row(en: "Folder", zh: "文件夹", ja: "フォルダ"),
        "마지막 동기화": Row(en: "Last sync", zh: "上次同步", ja: "最終同期"),
        "아직 없음": Row(en: "Not yet", zh: "尚无", ja: "まだありません"),
        "지금 동기화": Row(en: "Sync now", zh: "立即同步", ja: "今すぐ同期"),
        "앱 정보": Row(en: "About", zh: "关于", ja: "アプリ情報"),
        "버전": Row(en: "Version", zh: "版本", ja: "バージョン"),
        "Dropbox 연결 해제": Row(en: "Disconnect Dropbox", zh: "断开 Dropbox", ja: "Dropbox の接続を解除"),
        "이 폰에서만 연결을 끊어요. Dropbox의 파일과 맥 앱은 그대로예요.": Row(
            en: "Disconnects only this phone. Your Dropbox files and the Mac app stay as they are.",
            zh: "只断开这部手机。Dropbox 中的文件和 Mac 应用不受影响。",
            ja: "この端末だけ接続を解除します。Dropbox のファイルと Mac アプリはそのままです。"
        ),
        "Dropbox 연결을 해제할까요?": Row(en: "Disconnect Dropbox?", zh: "要断开 Dropbox 吗？", ja: "Dropbox の接続を解除しますか？"),
        "다시 쓰려면 Dropbox에 다시 로그인해야 해요.": Row(en: "You'll need to sign in to Dropbox again to use it.", zh: "再次使用时需要重新登录 Dropbox。", ja: "再び使うには Dropbox に再ログインが必要です。"),
        "아직 보내지 못한 변경은 사라져요.": Row(en: "Changes that haven't been sent yet will be lost.", zh: "尚未发送的更改将会丢失。", ja: "まだ送信していない変更は失われます。"),
        "연결 해제": Row(en: "Disconnect", zh: "断开", ja: "解除"),
        "취소": Row(en: "Cancel", zh: "取消", ja: "キャンセル"),
    ]
}
