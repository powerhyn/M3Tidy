package dev.meroomong.bulletjournal

import android.app.Activity
import android.app.Application
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import dev.meroomong.bulletjournal.core.PendingOp
import dev.meroomong.bulletjournal.data.Repository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class BulletApp : Application() {
    lateinit var repository: Repository
        private set

    /** 화면이 닫혀도 끝까지 보내기 위한 범위(공유로 추가할 때). */
    val backgroundScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onCreate() {
        super.onCreate()
        repository = Repository(this)
    }
}

/** 다른 앱의 공유 → 불렛저널: 글의 각 줄을 받은편지함에 넣는다. 화면 없이 바로 닫힌다. */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = application as BulletApp
        val text = if (intent?.action == Intent.ACTION_SEND) intent.getStringExtra(Intent.EXTRA_TEXT).orEmpty() else ""
        val items = text.lines().map { it.trim() }.filter { it.isNotEmpty() }

        when {
            items.isEmpty() -> Toast.makeText(this, "추가할 글이 없어요", Toast.LENGTH_SHORT).show()
            !app.repository.isConnected -> Toast.makeText(this, "먼저 불렛저널 앱에서 Dropbox를 연결해 주세요", Toast.LENGTH_LONG).show()
            else -> {
                items.forEach { app.repository.enqueue(PendingOp.Add(it)) }
                Toast.makeText(this, "받은편지함에 ${items.size}개 추가했어요", Toast.LENGTH_SHORT).show()
                app.backgroundScope.launch { runCatching { app.repository.sync() } }
            }
        }
        finish()
    }
}
