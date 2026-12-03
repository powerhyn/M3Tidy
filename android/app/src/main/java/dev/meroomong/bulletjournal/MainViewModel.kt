package dev.meroomong.bulletjournal

import android.app.Activity
import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.dropbox.core.InvalidAccessTokenException
import com.dropbox.core.NetworkIOException
import com.dropbox.core.android.Auth
import dev.meroomong.bulletjournal.core.DayFile
import dev.meroomong.bulletjournal.core.Inbox
import dev.meroomong.bulletjournal.core.InboxEntry
import dev.meroomong.bulletjournal.core.JournalDay
import dev.meroomong.bulletjournal.core.PendingOp
import dev.meroomong.bulletjournal.core.Task
import dev.meroomong.bulletjournal.data.DropboxConfig
import dev.meroomong.bulletjournal.data.DropboxStore
import dev.meroomong.bulletjournal.data.Repository
import dev.meroomong.bulletjournal.data.Snapshot
import dev.meroomong.bulletjournal.ui.Language
import dev.meroomong.bulletjournal.ui.Problem
import java.time.LocalDate
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class UiState(
    val connected: Boolean = false,
    val date: LocalDate? = null,
    val isToday: Boolean = false,
    val tasks: List<Task> = emptyList(),
    val inbox: List<InboxEntry> = emptyList(),
    val syncing: Boolean = false,
    val pendingCount: Int = 0,
    val syncedAt: Long? = null,
    /** 오프라인·오류 안내. */
    val problem: Problem? = null,
    val loadedOnce: Boolean = false,
    /** 하루 시작 시각(맥과 함께 씀)과 그 기준의 오늘. 마감 표시의 기준일. */
    val startHour: Int = 6,
    val today: LocalDate = LocalDate.now(),
    val language: Language = Language.KO,
)

class MainViewModel(app: Application) : AndroidViewModel(app) {
    private val repo = (app as BulletApp).repository
    private var awaitingAuth = false
    private val _state = MutableStateFlow(UiState())
    val state: StateFlow<UiState> = _state

    init {
        show(repo.snapshot, syncedOk = null)
    }

    private fun show(snapshot: Snapshot, syncedOk: Boolean?, problem: Problem? = null) {
        _state.update {
            it.copy(
                startHour = repo.startHour,
                today = JournalDay.today(startHour = repo.startHour),
                language = Language.fromCode(repo.languageCode),
                connected = repo.isConnected,
                date = snapshot.date,
                isToday = snapshot.isToday,
                tasks = DayFile.tasks(snapshot.dayText),
                inbox = Inbox.items(snapshot.inboxText),
                pendingCount = repo.pending.size,
                syncedAt = snapshot.syncedAt,
                problem = if (syncedOk == true) null else problem ?: it.problem,
                loadedOnce = it.loadedOnce || syncedOk == true || snapshot.syncedAt != null,
            )
        }
    }

    // MARK: 연결

    fun connect(activity: Activity) {
        awaitingAuth = true
        Auth.startOAuth2PKCE(activity, DropboxConfig.APP_KEY, DropboxConfig.requestConfig, DropboxConfig.SCOPES)
    }

    /** 화면이 다시 보일 때: 로그인에서 돌아왔으면 저장하고, 새로 받아 온다. */
    fun onResume() {
        if (awaitingAuth) {
            awaitingAuth = false
            Auth.getDbxCredential()?.let { repo.credential = it }
        }
        _state.update { it.copy(connected = repo.isConnected) }
        refresh()
    }

    fun disconnect() {
        repo.disconnect()
        _state.value = UiState(language = Language.fromCode(repo.languageCode))
    }

    // MARK: 설정

    fun setLanguage(language: Language) {
        repo.languageCode = language.code
        _state.update { it.copy(language = language) }
    }

    /** 하루 시작 시각을 바꾼다. 먼저 폰에 반영하고 `설정.md`로 보낸다. */
    fun setStartHour(hour: Int) {
        if (hour !in 0..23 || hour == repo.startHour) return
        repo.startHour = hour
        repo.enqueue(PendingOp.SetStartHour(hour))
        show(repo.snapshot, syncedOk = null)
        refresh()
    }

    // MARK: 동기화

    fun refresh() {
        if (!repo.isConnected || _state.value.syncing) return
        _state.update { it.copy(syncing = true) }
        viewModelScope.launch {
            try {
                show(repo.sync(), syncedOk = true)
            } catch (e: Exception) {
                show(repo.snapshot, syncedOk = false, problem = describe(e))
            } finally {
                _state.update { it.copy(syncing = false, pendingCount = repo.pending.size) }
            }
        }
    }

    private fun describe(e: Exception): Problem = when (e) {
        is NetworkIOException -> Problem.Offline
        is InvalidAccessTokenException, is Repository.NotConnected -> Problem.AuthLost
        is DropboxStore.Conflict -> Problem.Conflict
        else -> Problem.Other(e.message ?: e.javaClass.simpleName)
    }

    // MARK: 체크·추가 (먼저 화면에 반영하고 대기열로 보낸다)

    fun toggle(task: Task) {
        val date = _state.value.date ?: return
        val op = PendingOp.Toggle(JournalDay.fileName(date), task, done = !task.done)
        val snapshot = repo.snapshot
        op.applyTo(snapshot.dayText)?.let { repo.snapshot = snapshot.copy(dayText = it) }
        repo.enqueue(op)
        show(repo.snapshot, syncedOk = null)
        refresh()
    }

    fun add(text: String, due: LocalDate?) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return
        val op = PendingOp.Add(trimmed, due)
        val snapshot = repo.snapshot
        repo.snapshot = snapshot.copy(inboxText = op.applyTo(snapshot.inboxText))
        repo.enqueue(op)
        show(repo.snapshot, syncedOk = null)
        refresh()
    }
}
