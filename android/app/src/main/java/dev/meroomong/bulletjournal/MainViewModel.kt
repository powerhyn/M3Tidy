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
import dev.meroomong.bulletjournal.core.JournalDay
import dev.meroomong.bulletjournal.core.PendingOp
import dev.meroomong.bulletjournal.core.Task
import dev.meroomong.bulletjournal.data.DropboxConfig
import dev.meroomong.bulletjournal.data.DropboxStore
import dev.meroomong.bulletjournal.data.Repository
import dev.meroomong.bulletjournal.data.Snapshot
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
    val inbox: List<String> = emptyList(),
    val syncing: Boolean = false,
    val pendingCount: Int = 0,
    val syncedAt: Long? = null,
    /** 오프라인·오류 안내. */
    val problem: String? = null,
    val loadedOnce: Boolean = false,
)

class MainViewModel(app: Application) : AndroidViewModel(app) {
    private val repo = (app as BulletApp).repository
    private var awaitingAuth = false
    private val _state = MutableStateFlow(UiState())
    val state: StateFlow<UiState> = _state

    init {
        show(repo.snapshot, syncedOk = null)
    }

    private fun show(snapshot: Snapshot, syncedOk: Boolean?, problem: String? = null) {
        _state.update {
            it.copy(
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
        _state.value = UiState()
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

    private fun describe(e: Exception): String = when (e) {
        is NetworkIOException -> "오프라인이에요. 연결되면 보낼게요."
        is InvalidAccessTokenException, is Repository.NotConnected -> "Dropbox 연결이 끊겼어요. 다시 연결해 주세요."
        is DropboxStore.Conflict -> "맥과 동시에 고쳐서 잠시 뒤 다시 시도할게요."
        else -> "동기화 문제: ${e.message ?: e.javaClass.simpleName}"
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

    fun add(text: String) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return
        val op = PendingOp.Add(trimmed)
        val snapshot = repo.snapshot
        repo.snapshot = snapshot.copy(inboxText = op.applyTo(snapshot.inboxText))
        repo.enqueue(op)
        show(repo.snapshot, syncedOk = null)
        refresh()
    }
}
