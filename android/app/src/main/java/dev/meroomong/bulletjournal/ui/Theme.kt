package dev.meroomong.bulletjournal.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

/** 맥 앱(App/Theme.swift)과 같은 색. */
data class BulletColors(
    val accent: Color,
    val accentDecor: Color,
    val accentSoft: Color,
    val background: Color,
    val card: Color,
    val line: Color,
    val text: Color,
    val text2: Color,
    val text3: Color,
    val inbox: Color,
    val success: Color,
    val warning: Color,
    val chipBg: Color,
)

private val Light = BulletColors(
    accent = Color(0xFFD43C27), accentDecor = Color(0xFFEE5A46), accentSoft = Color(0xFFFDECE9),
    background = Color(0xFFF3F4F6), card = Color(0xFFFFFFFF), line = Color(0xFFE5E6EA),
    text = Color(0xFF1F2329), text2 = Color(0xFF6B7280), text3 = Color(0xFF9CA3AF),
    inbox = Color(0xFF137A6D), success = Color(0xFF1E8A5C), warning = Color(0xFFC2700F), chipBg = Color(0xFFF0F1F3),
)

private val Dark = BulletColors(
    accent = Color(0xFFD9452F), accentDecor = Color(0xFFF26B59), accentSoft = Color(0xFF3A2522),
    background = Color(0xFF1B1B1D), card = Color(0xFF2B2B2E), line = Color(0xFF3A3A3E),
    text = Color(0xFFF1F1F3), text2 = Color(0xFFA1A1A8), text3 = Color(0xFF75757C),
    inbox = Color(0xFF5AD6C4), success = Color(0xFF45C98F), warning = Color(0xFFF5AA55), chipBg = Color(0xFF38383C),
)

val LocalBulletColors = staticCompositionLocalOf { Light }

@Composable
fun BulletTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val colors = if (dark) Dark else Light
    val scheme = if (dark) {
        darkColorScheme(primary = colors.accent, background = colors.background, surface = colors.card, onSurface = colors.text)
    } else {
        lightColorScheme(primary = colors.accent, background = colors.background, surface = colors.card, onSurface = colors.text)
    }
    CompositionLocalProvider(LocalBulletColors provides colors) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
