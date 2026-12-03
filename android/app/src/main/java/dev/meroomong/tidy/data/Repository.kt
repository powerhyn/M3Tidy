package dev.meroomong.tidy.data

import android.content.Context
import com.dropbox.core.DbxRequestConfig
import com.dropbox.core.oauth.DbxCredential
import com.dropbox.core.v2.DbxClientV2
import dev.meroomong.tidy.core.Inbox
import dev.meroomong.tidy.core.JournalDay
import dev.meroomong.tidy.core.PendingOp
import dev.meroomong.tidy.core.SharedSettings
import dev.meroomong.tidy.core.Task
import java.time.LocalDate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

object DropboxConfig {
    /** 맥 앱과 같은 App key. PKCE 방식이라 비밀값이 아니다. */
    const val APP_KEY = "brzwqh5uc4d94n8"
    val SCOPES = listOf("files.metadata.read", "files.content.read", "files.content.write")
    val requestConfig: DbxRequestConfig = DbxRequestConfig.newBuilder("Tidy-Android/0.1").build()
}

/** 화면에 보여 줄 내용. 마지막으로 받은 것을 폰에 남겨 오프라인에서도 보여 준다. */
data class Snapshot(
    val date: LocalDate?,
    val isToday: Boolean,
    val dayText: String,
    val inboxText: String,
    val syncedAt: Long?,
)

/**
 * Dropbox 연결 정보, 오프라인 대기열, 마지막으로 받은 내용을 폰에 보관하고 동기화한다.
 *
 * 쓰기: 대기열의 할 일을 순서대로 "내려받기 → 적용 → 내가 본 버전일 때만 올리기". 충돌이면 다시(최대 3번).
 */
class Repository(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("tidy", Context.MODE_PRIVATE)
    /** 연결을 끊어도 남기는 이 기기만의 설정(언어). */
    private val devicePrefs = context.applicationContext.getSharedPreferences("tidy-device", Context.MODE_PRIVATE)
    private val mutex = Mutex()

    /** 보여 줄 내용이 바뀌었다(위젯을 다시 그린다). */
    var onChanged: (() -> Unit)? = null

    /** 바뀔 때마다 1씩 오른다. 떠 있는 위젯은 이 값을 구독해 다시 그린다. */
    private val _changes = MutableStateFlow(0)
    val changes: StateFlow<Int> = _changes

    private fun notifyChanged() {
        _changes.update { it + 1 }
        onChanged?.invoke()
    }

    // MARK: 연결

    var credential: DbxCredential?
        get() = prefs.getString(KEY_CREDENTIAL, null)?.let {
            runCatching { DbxCredential.Reader.readFully(it) }.getOrNull()
        }
        set(value) {
            prefs.edit().apply {
                if (value == null) remove(KEY_CREDENTIAL) else putString(KEY_CREDENTIAL, DbxCredential.Writer.writeToString(value))
            }.apply()
        }

    val isConnected: Boolean get() = credential != null

    fun disconnect() {
        prefs.edit().clear().apply()
        notifyChanged()
    }

    // MARK: 설정

    /** 언어 코드(ko·en·zh·ja). 기기마다 따로. */
    var languageCode: String?
        get() = devicePrefs.getString(KEY_LANGUAGE, null)
        set(value) {
            devicePrefs.edit().putString(KEY_LANGUAGE, value).apply()
        }

    /** 하루 시작 시각. 원본은 Dropbox의 `설정.md`(맥과 함께 씀), 여기는 마지막으로 받은 값. */
    var startHour: Int
        get() = prefs.getInt(KEY_START_HOUR, SharedSettings.DEFAULT_DAY_START_HOUR)
        set(value) {
            prefs.edit().putInt(KEY_START_HOUR, value).apply()
        }

    // MARK: 대기열

    val pending: List<PendingOp>
        get() = prefs.getString(KEY_PENDING, "").orEmpty().lines().filter { it.isNotBlank() }.mapNotNull(PendingOp::decode)

    private fun savePending(ops: List<PendingOp>) {
        prefs.edit().putString(KEY_PENDING, ops.joinToString("\n") { it.encode() }).apply()
    }

    @Synchronized
    fun enqueue(op: PendingOp) {
        savePending(pending + op)
    }

    // MARK: 마지막으로 받은 내용

    var snapshot: Snapshot
        get() = Snapshot(
            date = prefs.getString(KEY_DATE, null)?.let { runCatching { LocalDate.parse(it) }.getOrNull() },
            isToday = prefs.getBoolean(KEY_IS_TODAY, false),
            dayText = prefs.getString(KEY_DAY, "").orEmpty(),
            inboxText = prefs.getString(KEY_INBOX, "").orEmpty(),
            syncedAt = prefs.getLong(KEY_SYNCED, 0L).takeIf { it > 0 },
        )
        set(value) {
            prefs.edit()
                .putString(KEY_DATE, value.date?.toString())
                .putBoolean(KEY_IS_TODAY, value.isToday)
                .putString(KEY_DAY, value.dayText)
                .putString(KEY_INBOX, value.inboxText)
                .putLong(KEY_SYNCED, value.syncedAt ?: 0L)
                .apply()
            notifyChanged()
        }

    // MARK: 체크·추가 (앱과 위젯이 함께 쓴다: 먼저 폰에 반영하고 대기열로 보낸다)

    /** 보고 있는 날의 할 일 완료 여부를 바꾼다. 보는 날이 없으면 false. */
    fun toggleLocally(task: Task): Boolean {
        val date = snapshot.date ?: return false
        val op = PendingOp.Toggle(JournalDay.fileName(date), task, done = !task.done)
        enqueue(op)
        val current = snapshot
        op.applyTo(current.dayText)?.let { snapshot = current.copy(dayText = it) }
        return true
    }

    /** 받은편지함에 넣는다. */
    fun addLocally(text: String, due: LocalDate?): Boolean {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return false
        val op = PendingOp.Add(trimmed, due)
        enqueue(op)
        val current = snapshot
        snapshot = current.copy(inboxText = op.applyTo(current.inboxText))
        return true
    }

    // MARK: 동기화

    /** 대기열을 보내고 최신 내용을 받아 온다. 실패하면 예외(대기열은 남는다). */
    suspend fun sync(): Snapshot = withContext(Dispatchers.IO) {
        mutex.withLock {
            val credential = credential ?: throw NotConnected()
            val store = DropboxStore(DbxClientV2(DropboxConfig.requestConfig, credential))

            flush(store)

            // 하루 시작 시각: 아직 못 보낸 변경이 있으면 그 값을, 없으면 Dropbox 값을 따른다.
            val remoteHour = SharedSettings.parse(store.download(SharedSettings.FILE_NAME)?.text.orEmpty()).dayStartHour
            startHour = pending.filterIsInstance<PendingOp.SetStartHour>().lastOrNull()?.hour ?: remoteHour

            val today = JournalDay.today(startHour = startHour)
            val names = store.listNames()
            val date = JournalDay.pickDisplay(names, today)
            val dayText = date?.let { store.download(JournalDay.fileName(it))?.text }.orEmpty()
            val inboxText = store.download(Inbox.FILE_NAME)?.text.orEmpty()
            Snapshot(date, date == today, dayText, inboxText, System.currentTimeMillis()).also { snapshot = it }
        }
    }

    private fun flush(store: DropboxStore) {
        var ops = pending
        while (ops.isNotEmpty()) {
            send(store, ops.first())
            // 보내는 사이 새로 쌓인 것도 남긴다.
            synchronized(this) {
                val now = pending
                ops = if (now.firstOrNull() == ops.first()) now.drop(1) else now
                savePending(ops)
            }
        }
    }

    private fun send(store: DropboxStore, op: PendingOp) {
        repeat(MAX_RETRIES) {
            val remote = store.download(op.fileName)
            val updated = op.applyTo(remote?.text) ?: return  // 이미 반영됐거나 대상이 사라짐
            try {
                store.upload(op.fileName, updated, remote?.rev)
                return
            } catch (e: DropboxStore.Conflict) {
                // 그 사이 맥이 바꿈 → 다시 받아 다시 적용
            }
        }
        throw DropboxStore.Conflict()
    }

    class NotConnected : Exception()

    private companion object {
        const val KEY_CREDENTIAL = "credential"
        const val KEY_PENDING = "pending"
        const val KEY_DATE = "date"
        const val KEY_IS_TODAY = "isToday"
        const val KEY_DAY = "dayText"
        const val KEY_INBOX = "inboxText"
        const val KEY_SYNCED = "syncedAt"
        const val KEY_START_HOUR = "startHour"
        const val KEY_LANGUAGE = "language"
        const val MAX_RETRIES = 3
    }
}
