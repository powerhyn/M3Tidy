package dev.meroomong.tidy.ui

import androidx.compose.runtime.staticCompositionLocalOf
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

/**
 * 언어팩. 시스템 언어와 무관하게 앱 설정에서 고른다(기본 한국어, 기기마다 따로 저장).
 * 데이터 파일 이름(받은편지함.md, 예정.md, 설정.md, 할일 폴더)은 번역하지 않는다.
 */
enum class Language(val code: String, val nativeName: String) {
    KO("ko", "한국어"),
    EN("en", "English"),
    ZH("zh", "中文（简体）"),
    JA("ja", "日本語");

    val strings: Strings
        get() = when (this) {
            KO -> Korean
            EN -> English
            ZH -> Chinese
            JA -> Japanese
        }

    companion object {
        fun fromCode(code: String?): Language = entries.firstOrNull { it.code == code } ?: KO
    }
}

/** 동기화 문제. 화면에서 고른 언어로 문구를 만든다. */
sealed interface Problem {
    data object Offline : Problem
    data object AuthLost : Problem
    data object Conflict : Problem
    data class Other(val message: String) : Problem
}

abstract class Strings {
    abstract val locale: Locale
    abstract val dateFormat: DateTimeFormatter
    abstract val syncedFormat: DateTimeFormatter

    // 연결
    abstract val appName: String
    abstract val connectIntro: String
    abstract val connectButton: String

    // 오늘 화면
    abstract val titleTasks: String
    abstract val titleToday: String
    abstract val titleBeforeReview: String
    abstract val notReviewed: String
    abstract val noDateFile: String
    abstract val loading: String
    abstract val noTasks: String
    abstract val allDone: String
    abstract fun doneHeader(n: Int): String
    abstract fun inboxHeader(n: Int): String
    abstract val inboxNote: String
    abstract val syncing: String
    abstract fun pending(n: Int): String
    abstract val synced: String
    abstract val statOpen: String
    abstract val statDone: String
    abstract val statInbox: String
    abstract val addPlaceholder: String
    abstract val addButton: String

    // 마감
    abstract val dueAsap: String
    abstract val dueToday: String
    abstract val dueTomorrow: String
    abstract fun overdue(days: Long): String
    abstract val dueTitle: String
    abstract val dueNone: String
    abstract val ok: String
    abstract val cancel: String

    // 설정
    abstract val settings: String
    abstract val back: String
    abstract val status: String
    abstract val statusProblem: String
    abstract val statusConnected: String
    abstract val folder: String
    abstract val lastSync: String
    abstract val notYet: String
    abstract val toSend: String
    abstract fun count(n: Int): String
    abstract val syncNow: String
    abstract val general: String
    abstract val dayStart: String
    abstract val dayStartNote: String
    abstract val language: String
    abstract val about: String
    abstract val version: String
    abstract val disconnect: String
    abstract val disconnectNote: String
    abstract val disconnectTitle: String
    abstract val disconnectBody: String
    abstract fun disconnectLost(n: Int): String
    abstract val disconnectConfirm: String

    // 오류·공유
    abstract val offline: String
    abstract val authLost: String
    abstract val conflict: String
    abstract fun syncProblem(message: String): String
    abstract val shareEmpty: String
    abstract val shareNotConnected: String
    abstract fun shareAdded(n: Int): String

    // 홈 화면 위젯
    abstract fun widgetLeft(n: Int): String
    abstract val widgetConnect: String
    abstract val widgetAdd: String
    abstract val widgetCheck: String

    fun problem(p: Problem): String = when (p) {
        Problem.Offline -> offline
        Problem.AuthLost -> authLost
        Problem.Conflict -> conflict
        is Problem.Other -> syncProblem(p.message)
    }

    fun hour(h: Int): String = "%02d:00".format(h)

    /** 마감 칩 글자. 지났으면 overdue = true. */
    fun dueLabel(due: LocalDate, today: LocalDate): Pair<String, Boolean> {
        val days = ChronoUnit.DAYS.between(today, due)
        return when {
            days < 0 -> overdue(-days) to true
            days == 0L -> dueToday to false
            days == 1L -> dueTomorrow to false
            else -> "D-$days" to false
        }
    }
}

object Korean : Strings() {
    override val locale: Locale = Locale.KOREAN
    override val dateFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("M월 d일 (E)", locale)
    override val syncedFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("M월 d일 a h:mm", locale)
    override val appName = "Tidy"
    override val connectIntro = "Dropbox에 연결하면 맥과 같은 오늘 목록을 보고, 체크하고, 받은편지함에 할 일을 넣을 수 있어요."
    override val connectButton = "Dropbox 연결"
    override val titleTasks = "할 일"
    override val titleToday = "오늘"
    override val titleBeforeReview = "정리 전"
    override val notReviewed = "맥에서 아직 오늘 아침 정리를 안 했어요. 마지막 목록을 보여 줘요."
    override val noDateFile = "아직 날짜 파일이 없어요. 맥에서 아침 정리를 하면 생겨요."
    override val loading = "불러오는 중이에요…"
    override val noTasks = "할 일이 없어요."
    override val allDone = "모두 끝냈어요!"
    override fun doneHeader(n: Int) = "완료됨 $n"
    override fun inboxHeader(n: Int) = "받은편지함 $n"
    override val inboxNote = "맥의 아침 정리 때 처리돼요"
    override val syncing = "동기화 중…"
    override fun pending(n: Int) = "보낼 것 ${n}개"
    override val synced = "동기화됨"
    override val statOpen = "남음"
    override val statDone = "완료"
    override val statInbox = "받은편지함"
    override val addPlaceholder = "받은편지함에 할 일 추가"
    override val addButton = "추가"
    override val dueAsap = "ASAP"
    override val dueToday = "오늘"
    override val dueTomorrow = "내일"
    override fun overdue(days: Long) = "${days}일 지남"
    override val dueTitle = "마감 날짜"
    override val dueNone = "마감 없음(ASAP)"
    override val ok = "확인"
    override val cancel = "취소"
    override val settings = "설정"
    override val back = "뒤로"
    override val status = "상태"
    override val statusProblem = "문제 있음"
    override val statusConnected = "연결됨"
    override val folder = "폴더"
    override val lastSync = "마지막 동기화"
    override val notYet = "아직 없음"
    override val toSend = "보낼 것"
    override fun count(n: Int) = "${n}개"
    override val syncNow = "지금 동기화"
    override val general = "일반"
    override val dayStart = "하루 시작 시각"
    override val dayStartNote = "맥과 함께 써요. 이 시각 전은 전날로 봐요."
    override val language = "언어"
    override val about = "앱 정보"
    override val version = "버전"
    override val disconnect = "Dropbox 연결 해제"
    override val disconnectNote = "이 폰에서만 연결을 끊어요. Dropbox의 파일과 맥 앱은 그대로예요."
    override val disconnectTitle = "Dropbox 연결을 해제할까요?"
    override val disconnectBody = "다시 쓰려면 Dropbox에 다시 로그인해야 해요."
    override fun disconnectLost(n: Int) = "아직 보내지 못한 ${n}개는 사라져요."
    override val disconnectConfirm = "연결 해제"
    override val offline = "오프라인이에요. 연결되면 보낼게요."
    override val authLost = "Dropbox 연결이 끊겼어요. 다시 연결해 주세요."
    override val conflict = "맥과 동시에 고쳐서 잠시 뒤 다시 시도할게요."
    override fun syncProblem(message: String) = "동기화 문제: $message"
    override val shareEmpty = "추가할 글이 없어요"
    override val shareNotConnected = "먼저 Tidy 앱에서 Dropbox를 연결해 주세요"
    override fun shareAdded(n: Int) = "받은편지함에 ${n}개 추가했어요"
    override fun widgetLeft(n: Int) = "남은 $n"
    override val widgetConnect = "Tidy 앱에서 Dropbox를 연결해 주세요"
    override val widgetAdd = "할 일 추가"
    override val widgetCheck = "완료"
}

object English : Strings() {
    override val locale: Locale = Locale.ENGLISH
    override val dateFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("EEE, MMM d", locale)
    override val syncedFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("MMM d, h:mm a", locale)
    override val appName = "Tidy"
    override val connectIntro = "Connect Dropbox to see the same today list as your Mac, check things off, and add tasks to your inbox."
    override val connectButton = "Connect Dropbox"
    override val titleTasks = "Tasks"
    override val titleToday = "Today"
    override val titleBeforeReview = "Not reviewed"
    override val notReviewed = "Today's morning review hasn't been done on the Mac yet. Showing the last list."
    override val noDateFile = "No day file yet. It appears after the morning review on the Mac."
    override val loading = "Loading…"
    override val noTasks = "No tasks."
    override val allDone = "All done!"
    override fun doneHeader(n: Int) = "Completed $n"
    override fun inboxHeader(n: Int) = "Inbox $n"
    override val inboxNote = "Handled during the morning review on the Mac"
    override val syncing = "Syncing…"
    override fun pending(n: Int) = "$n to send"
    override val synced = "Synced"
    override val statOpen = "Left"
    override val statDone = "Done"
    override val statInbox = "Inbox"
    override val addPlaceholder = "Add a task to the inbox"
    override val addButton = "Add"
    override val dueAsap = "ASAP"
    override val dueToday = "Today"
    override val dueTomorrow = "Tomorrow"
    override fun overdue(days: Long) = if (days == 1L) "1 day late" else "$days days late"
    override val dueTitle = "Due date"
    override val dueNone = "No due date (ASAP)"
    override val ok = "OK"
    override val cancel = "Cancel"
    override val settings = "Settings"
    override val back = "Back"
    override val status = "Status"
    override val statusProblem = "Problem"
    override val statusConnected = "Connected"
    override val folder = "Folder"
    override val lastSync = "Last sync"
    override val notYet = "Not yet"
    override val toSend = "To send"
    override fun count(n: Int) = "$n"
    override val syncNow = "Sync now"
    override val general = "General"
    override val dayStart = "Day starts at"
    override val dayStartNote = "Shared with the Mac. Times before this count as the previous day."
    override val language = "Language"
    override val about = "About"
    override val version = "Version"
    override val disconnect = "Disconnect Dropbox"
    override val disconnectNote = "Only this phone is disconnected. Your Dropbox files and the Mac app stay as they are."
    override val disconnectTitle = "Disconnect Dropbox?"
    override val disconnectBody = "You'll need to sign in to Dropbox again to use the app."
    override fun disconnectLost(n: Int) = "$n unsent change(s) will be lost."
    override val disconnectConfirm = "Disconnect"
    override val offline = "You're offline. Changes will be sent when you reconnect."
    override val authLost = "Dropbox was disconnected. Please connect again."
    override val conflict = "Edited at the same time as the Mac. Retrying shortly."
    override fun syncProblem(message: String) = "Sync problem: $message"
    override val shareEmpty = "Nothing to add"
    override val shareNotConnected = "Connect Dropbox in the Tidy app first"
    override fun shareAdded(n: Int) = "Added $n to the inbox"
    override fun widgetLeft(n: Int) = "$n left"
    override val widgetConnect = "Open Tidy to connect Dropbox"
    override val widgetAdd = "Add a task"
    override val widgetCheck = "Done"
}

object Chinese : Strings() {
    override val locale: Locale = Locale.SIMPLIFIED_CHINESE
    override val dateFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("M月d日 (E)", locale)
    override val syncedFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("M月d日 HH:mm", locale)
    override val appName = "Tidy"
    override val connectIntro = "连接 Dropbox 后，可以查看与 Mac 相同的今日清单、勾选完成，并向收件箱添加待办。"
    override val connectButton = "连接 Dropbox"
    override val titleTasks = "待办"
    override val titleToday = "今天"
    override val titleBeforeReview = "未整理"
    override val notReviewed = "Mac 上还没有完成今天的晨间整理。正在显示上一份清单。"
    override val noDateFile = "还没有日期文件。在 Mac 上完成晨间整理后就会生成。"
    override val loading = "加载中…"
    override val noTasks = "没有待办。"
    override val allDone = "全部完成！"
    override fun doneHeader(n: Int) = "已完成 $n"
    override fun inboxHeader(n: Int) = "收件箱 $n"
    override val inboxNote = "将在 Mac 的晨间整理时处理"
    override val syncing = "同步中…"
    override fun pending(n: Int) = "待发送 $n 项"
    override val synced = "已同步"
    override val statOpen = "剩余"
    override val statDone = "完成"
    override val statInbox = "收件箱"
    override val addPlaceholder = "向收件箱添加待办"
    override val addButton = "添加"
    override val dueAsap = "ASAP"
    override val dueToday = "今天"
    override val dueTomorrow = "明天"
    override fun overdue(days: Long) = "已逾期 $days 天"
    override val dueTitle = "截止日期"
    override val dueNone = "无截止日期（ASAP）"
    override val ok = "确定"
    override val cancel = "取消"
    override val settings = "设置"
    override val back = "返回"
    override val status = "状态"
    override val statusProblem = "有问题"
    override val statusConnected = "已连接"
    override val folder = "文件夹"
    override val lastSync = "上次同步"
    override val notYet = "尚无"
    override val toSend = "待发送"
    override fun count(n: Int) = "$n 项"
    override val syncNow = "立即同步"
    override val general = "通用"
    override val dayStart = "每天开始时间"
    override val dayStartNote = "与 Mac 共用。此时间之前算作前一天。"
    override val language = "语言"
    override val about = "关于"
    override val version = "版本"
    override val disconnect = "断开 Dropbox"
    override val disconnectNote = "只断开这台手机。Dropbox 中的文件和 Mac 应用不受影响。"
    override val disconnectTitle = "要断开 Dropbox 吗？"
    override val disconnectBody = "再次使用需要重新登录 Dropbox。"
    override fun disconnectLost(n: Int) = "尚未发送的 $n 项将会丢失。"
    override val disconnectConfirm = "断开"
    override val offline = "当前离线。联网后会自动发送。"
    override val authLost = "Dropbox 连接已断开，请重新连接。"
    override val conflict = "与 Mac 同时修改，稍后会重试。"
    override fun syncProblem(message: String) = "同步出错：$message"
    override val shareEmpty = "没有可添加的内容"
    override val shareNotConnected = "请先在 Tidy 应用中连接 Dropbox"
    override fun shareAdded(n: Int) = "已向收件箱添加 $n 项"
    override fun widgetLeft(n: Int) = "剩余 $n"
    override val widgetConnect = "请在 Tidy 中连接 Dropbox"
    override val widgetAdd = "添加任务"
    override val widgetCheck = "完成"
}

object Japanese : Strings() {
    override val locale: Locale = Locale.JAPANESE
    override val dateFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("M月d日 (E)", locale)
    override val syncedFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("M月d日 H:mm", locale)
    override val appName = "Tidy"
    override val connectIntro = "Dropbox に接続すると、Mac と同じ今日のリストを見たり、チェックしたり、受信箱にタスクを追加したりできます。"
    override val connectButton = "Dropbox に接続"
    override val titleTasks = "タスク"
    override val titleToday = "今日"
    override val titleBeforeReview = "未整理"
    override val notReviewed = "Mac で今日の朝の整理がまだです。最後のリストを表示しています。"
    override val noDateFile = "まだ日付ファイルがありません。Mac で朝の整理をすると作成されます。"
    override val loading = "読み込み中…"
    override val noTasks = "タスクはありません。"
    override val allDone = "すべて完了しました！"
    override fun doneHeader(n: Int) = "完了 $n"
    override fun inboxHeader(n: Int) = "受信箱 $n"
    override val inboxNote = "Mac の朝の整理で処理されます"
    override val syncing = "同期中…"
    override fun pending(n: Int) = "未送信 $n 件"
    override val synced = "同期済み"
    override val statOpen = "残り"
    override val statDone = "完了"
    override val statInbox = "受信箱"
    override val addPlaceholder = "受信箱にタスクを追加"
    override val addButton = "追加"
    override val dueAsap = "ASAP"
    override val dueToday = "今日"
    override val dueTomorrow = "明日"
    override fun overdue(days: Long) = "${days}日超過"
    override val dueTitle = "期限"
    override val dueNone = "期限なし（ASAP）"
    override val ok = "OK"
    override val cancel = "キャンセル"
    override val settings = "設定"
    override val back = "戻る"
    override val status = "状態"
    override val statusProblem = "問題あり"
    override val statusConnected = "接続済み"
    override val folder = "フォルダ"
    override val lastSync = "最終同期"
    override val notYet = "まだありません"
    override val toSend = "未送信"
    override fun count(n: Int) = "$n 件"
    override val syncNow = "今すぐ同期"
    override val general = "一般"
    override val dayStart = "1日の開始時刻"
    override val dayStartNote = "Mac と共通です。この時刻より前は前日として扱います。"
    override val language = "言語"
    override val about = "アプリ情報"
    override val version = "バージョン"
    override val disconnect = "Dropbox の接続を解除"
    override val disconnectNote = "このスマホだけ接続を解除します。Dropbox のファイルと Mac アプリはそのままです。"
    override val disconnectTitle = "Dropbox の接続を解除しますか？"
    override val disconnectBody = "再び使うには Dropbox にもう一度ログインする必要があります。"
    override fun disconnectLost(n: Int) = "未送信の $n 件は失われます。"
    override val disconnectConfirm = "接続を解除"
    override val offline = "オフラインです。接続したら送信します。"
    override val authLost = "Dropbox の接続が切れました。もう一度接続してください。"
    override val conflict = "Mac と同時に編集されました。少し後で再試行します。"
    override fun syncProblem(message: String) = "同期の問題: $message"
    override val shareEmpty = "追加する内容がありません"
    override val shareNotConnected = "先にTidyアプリで Dropbox に接続してください"
    override fun shareAdded(n: Int) = "受信箱に $n 件追加しました"
    override fun widgetLeft(n: Int) = "残り $n"
    override val widgetConnect = "Tidy アプリで Dropbox に接続してください"
    override val widgetAdd = "タスクを追加"
    override val widgetCheck = "完了"
}

val LocalStrings = staticCompositionLocalOf<Strings> { Korean }
