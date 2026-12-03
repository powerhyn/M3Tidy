package dev.meroomong.tidy

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.meroomong.tidy.ui.TidyTheme
import dev.meroomong.tidy.ui.ConnectScreen
import dev.meroomong.tidy.ui.LocalStrings
import dev.meroomong.tidy.ui.SettingsScreen
import dev.meroomong.tidy.ui.TodayScreen

class MainActivity : ComponentActivity() {
    private val viewModel: MainViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) handleWidgetIntent(intent)
        setContent {
            TidyTheme {
                val state by viewModel.state.collectAsStateWithLifecycle()
                var showSettings by rememberSaveable { mutableStateOf(false) }
                CompositionLocalProvider(LocalStrings provides state.language.strings) {
                    when {
                        !state.connected -> {
                            LaunchedEffect(Unit) { showSettings = false }
                            ConnectScreen(
                                language = state.language,
                                onConnect = { viewModel.connect(this) },
                                onSetLanguage = viewModel::setLanguage,
                            )
                        }
                        showSettings -> {
                            BackHandler { showSettings = false }
                            SettingsScreen(
                                state = state,
                                onBack = { showSettings = false },
                                onSyncNow = viewModel::refresh,
                                onDisconnect = viewModel::disconnect,
                                onSetStartHour = viewModel::setStartHour,
                                onSetLanguage = viewModel::setLanguage,
                            )
                        }
                        else -> TodayScreen(
                            state = state,
                            onRefresh = viewModel::refresh,
                            onToggle = viewModel::toggle,
                            onAdd = viewModel::add,
                            onOpenSettings = { showSettings = true },
                        )
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleWidgetIntent(intent)
    }

    /** 위젯의 + 버튼으로 열렸으면 추가 칸에 바로 입력하게 한다. */
    private fun handleWidgetIntent(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_FOCUS_ADD, false) == true) {
            intent.removeExtra(EXTRA_FOCUS_ADD)
            viewModel.requestAddFocus()
        }
    }

    companion object {
        const val EXTRA_FOCUS_ADD = "focusAdd"
    }

    override fun onResume() {
        super.onResume()
        viewModel.onResume()
    }
}
