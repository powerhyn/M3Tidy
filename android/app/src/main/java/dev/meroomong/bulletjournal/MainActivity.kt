package dev.meroomong.bulletjournal

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.meroomong.bulletjournal.ui.BulletTheme
import dev.meroomong.bulletjournal.ui.ConnectScreen
import dev.meroomong.bulletjournal.ui.SettingsScreen
import dev.meroomong.bulletjournal.ui.TodayScreen

class MainActivity : ComponentActivity() {
    private val viewModel: MainViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            BulletTheme {
                val state by viewModel.state.collectAsStateWithLifecycle()
                var showSettings by rememberSaveable { mutableStateOf(false) }
                when {
                    !state.connected -> {
                        LaunchedEffect(Unit) { showSettings = false }
                        ConnectScreen(onConnect = { viewModel.connect(this) })
                    }
                    showSettings -> {
                        BackHandler { showSettings = false }
                        SettingsScreen(
                            state = state,
                            onBack = { showSettings = false },
                            onSyncNow = viewModel::refresh,
                            onDisconnect = viewModel::disconnect,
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

    override fun onResume() {
        super.onResume()
        viewModel.onResume()
    }
}
