package dev.meroomong.bulletjournal

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.meroomong.bulletjournal.ui.BulletTheme
import dev.meroomong.bulletjournal.ui.ConnectScreen
import dev.meroomong.bulletjournal.ui.TodayScreen

class MainActivity : ComponentActivity() {
    private val viewModel: MainViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            BulletTheme {
                val state by viewModel.state.collectAsStateWithLifecycle()
                if (state.connected) {
                    TodayScreen(
                        state = state,
                        onRefresh = viewModel::refresh,
                        onToggle = viewModel::toggle,
                        onAdd = viewModel::add,
                        onDisconnect = viewModel::disconnect,
                    )
                } else {
                    ConnectScreen(onConnect = { viewModel.connect(this) })
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        viewModel.onResume()
    }
}
