package dev.meroomong.tidy

import android.app.Activity
import android.app.Application
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import dev.meroomong.tidy.core.PendingOp
import dev.meroomong.tidy.data.Repository
import dev.meroomong.tidy.ui.Language
import dev.meroomong.tidy.widget.TidyWidget
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class TidyApp : Application() {
    lateinit var repository: Repository
        private set

    /** 화면이 닫혀도 끝까지 보내기 위한 범위(공유로 추가할 때). */
    val backgroundScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onCreate() {
        super.onCreate()
        repository = Repository(this)
        // 내용이 바뀌면 홈 화면 위젯도 다시 그린다.
        repository.onChanged = { refreshWidgets() }
        // 앱이 (업데이트 뒤 등으로) 새로 시작되면 위젯을 다시 그린다. 안 그러면 "불러오는 중"에 멈출 수 있다.
        refreshWidgets()
    }

    fun refreshWidgets() {
        backgroundScope.launch { runCatching { TidyWidget().updateAll(this@TidyApp) } }
    }

    /** 화면 없이(위젯·공유에서) 보내고 받아 온다. 실패하면 대기열에 남아 다음에 보낸다. */
    fun syncInBackground() {
        if (!repository.isConnected) return
        backgroundScope.launch { runCatching { repository.sync() } }
    }
}

/** 다른 앱의 공유 → Tidy: 글의 각 줄을 받은편지함에 넣는다. 화면 없이 바로 닫힌다. */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = application as TidyApp
        val strings = Language.fromCode(app.repository.languageCode).strings
        val text = if (intent?.action == Intent.ACTION_SEND) intent.getStringExtra(Intent.EXTRA_TEXT).orEmpty() else ""
        val items = text.lines().map { it.trim() }.filter { it.isNotEmpty() }

        when {
            items.isEmpty() -> Toast.makeText(this, strings.shareEmpty, Toast.LENGTH_SHORT).show()
            !app.repository.isConnected -> Toast.makeText(this, strings.shareNotConnected, Toast.LENGTH_LONG).show()
            else -> {
                items.forEach { app.repository.enqueue(PendingOp.Add(it)) }
                Toast.makeText(this, strings.shareAdded(items.size), Toast.LENGTH_SHORT).show()
                app.syncInBackground()
            }
        }
        finish()
    }
}
