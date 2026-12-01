package dev.meroomong.bulletjournal.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.TextButton
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.meroomong.bulletjournal.R
import dev.meroomong.bulletjournal.UiState
import dev.meroomong.bulletjournal.core.Task
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

// 간격 기준(맥과 같음): 가장자리 16, 묶음 사이 12, 줄 사이 6, 카드 안쪽 12.
private val Edge = 16.dp
private val SectionGap = 12.dp
private val RowGap = 6.dp
private val CardPadding = 12.dp
private val Radius = RoundedCornerShape(10.dp)
private val dateFormat = DateTimeFormatter.ofPattern("M월 d일 (E)", Locale.KOREAN)

private val colors @Composable get() = LocalBulletColors.current

// MARK: - 연결 화면

@Composable
fun ConnectScreen(onConnect: () -> Unit) {
    Box(
        Modifier.fillMaxSize().background(colors.background).windowInsetsPadding(WindowInsets.safeDrawing).padding(Edge),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.widthIn(max = 360.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(colors.card).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(SectionGap),
        ) {
            AppBadge(48)
            Text("불렛저널", color = colors.text, fontSize = 22.sp, fontWeight = FontWeight.Bold)
            Text(
                "Dropbox에 연결하면 맥과 같은 오늘 목록을 보고, 체크하고, 받은편지함에 할 일을 넣을 수 있어요.",
                color = colors.text2, fontSize = 14.sp, lineHeight = 20.sp,
            )
            Spacer(Modifier.size(4.dp))
            PrimaryButton("Dropbox 연결", onConnect)
        }
    }
}

// MARK: - 오늘 화면

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TodayScreen(
    state: UiState,
    onRefresh: () -> Unit,
    onToggle: (Task) -> Unit,
    onAdd: (String) -> Unit,
    onOpenSettings: () -> Unit,
) {
    var showDone by rememberSaveable { mutableStateOf(true) }
    val open = state.tasks.filter { !it.done }
    val done = state.tasks.filter { it.done }

    PullToRefreshBox(
        isRefreshing = state.syncing,
        onRefresh = onRefresh,
        modifier = Modifier.fillMaxSize().background(colors.background),
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing),
            contentPadding = PaddingValues(Edge),
            verticalArrangement = Arrangement.spacedBy(RowGap),
        ) {
            item { Header(state, onOpenSettings) }
            item { Spacer(Modifier.size(SectionGap - RowGap)) }
            item { Stats(open.size, done.size, state.inbox.size) }
            item { Spacer(Modifier.size(SectionGap - RowGap)) }
            item { AddField(onAdd) }
            item { Spacer(Modifier.size(SectionGap - RowGap)) }

            when {
                state.date == null && state.loadedOnce -> item {
                    Note("아직 날짜 파일이 없어요. 맥에서 아침 정리를 하면 생겨요.")
                }
                state.date == null -> item { Note("불러오는 중이에요…") }
                state.tasks.isEmpty() -> item { Note("할 일이 없어요.") }
                open.isEmpty() -> item { Note("모두 끝냈어요!", colors.success) }
            }

            items(open, key = { "o-" + it.text + it.carry }) { TaskRow(it, onToggle) }

            if (done.isNotEmpty()) {
                item {
                    Text(
                        "완료됨 ${done.size} " + if (showDone) "▾" else "▸",
                        color = colors.text2, fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.fillMaxWidth().clickable { showDone = !showDone }.padding(top = SectionGap - RowGap, bottom = 2.dp),
                    )
                }
                if (showDone) items(done, key = { "d-" + it.text + it.carry }) { TaskRow(it, onToggle) }
            }

            if (state.inbox.isNotEmpty()) {
                item {
                    Column(Modifier.padding(top = SectionGap - RowGap, bottom = 2.dp)) {
                        Text("받은편지함 ${state.inbox.size}", color = colors.inbox, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        Text("맥의 아침 정리 때 처리돼요", color = colors.text2, fontSize = 12.sp)
                    }
                }
                items(state.inbox) { InboxRow(it) }
            }

        }
    }
}

@Composable
private fun Header(state: UiState, onOpenSettings: () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        AppBadge(32)
        Column(Modifier.weight(1f)) {
            val title = when {
                state.date == null -> "할 일"
                state.isToday -> "오늘"
                else -> "정리 전"
            }
            Text(title, color = colors.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            state.date?.let { Text(it.format(dateFormat), color = colors.text2, fontSize = 12.sp) }
        }
        SyncStatus(state)
        IconButton(R.drawable.ic_settings, "설정", onOpenSettings)
    }
    if (state.date != null && !state.isToday) {
        Text(
            "맥에서 아직 오늘 아침 정리를 안 했어요. 마지막 목록을 보여 줘요.",
            color = colors.warning, fontSize = 12.sp, modifier = Modifier.padding(top = 8.dp),
        )
    }
}

@Composable
private fun SyncStatus(state: UiState) {
    val (text, color) = when {
        state.syncing -> "동기화 중…" to colors.text2
        state.problem != null -> state.problem to colors.warning
        state.pendingCount > 0 -> "보낼 것 ${state.pendingCount}개" to colors.warning
        state.syncedAt != null -> "동기화됨" to colors.text3
        else -> "" to colors.text3
    }
    Text(text, color = color, fontSize = 11.sp, maxLines = 2, modifier = Modifier.widthIn(max = 170.dp))
}

@Composable
private fun Stats(open: Int, done: Int, inbox: Int) {
    Row(Modifier.fillMaxWidth().clip(Radius).background(colors.card).padding(vertical = CardPadding)) {
        Stat("$open", "남음", colors.accent, Modifier.weight(1f))
        Stat("$done", "완료", colors.success, Modifier.weight(1f))
        Stat("$inbox", "받은편지함", if (inbox > 0) colors.inbox else colors.text3, Modifier.weight(1f))
    }
}

@Composable
private fun Stat(value: String, label: String, color: Color, modifier: Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, color = color, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
        Text(label, color = colors.text2, fontSize = 11.sp)
    }
}

@Composable
private fun AddField(onAdd: (String) -> Unit) {
    val field = rememberTextFieldState()
    val submit = {
        onAdd(field.text.toString())
        field.clearText()
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp).clip(Radius).background(colors.card).padding(horizontal = CardPadding),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("+", color = colors.accent, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        BasicTextField(
            state = field,
            lineLimits = TextFieldLineLimits.SingleLine,
            textStyle = TextStyle(color = colors.text, fontSize = 16.sp),
            cursorBrush = SolidColor(colors.accentDecor),
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
            onKeyboardAction = { submit() },
            modifier = Modifier.weight(1f),
            decorator = { inner ->
                Box {
                    if (field.text.isEmpty()) Text("받은편지함에 할 일 추가", color = colors.text3, fontSize = 16.sp)
                    inner()
                }
            },
        )
        if (field.text.isNotBlank()) {
            Text(
                "추가", color = colors.accent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clickable(role = Role.Button, onClick = submit).padding(8.dp),
            )
        }
    }
}

@Composable
private fun TaskRow(task: Task, onToggle: (Task) -> Unit) {
    val red = task.overMigrated && !task.done
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(Radius).background(colors.card)
            .clickable(role = Role.Checkbox) { onToggle(task) }
            .padding(horizontal = CardPadding, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        CheckCircle(task.done, if (task.done) colors.success else if (red) colors.accent else colors.text3)
        Text(
            task.text,
            color = when {
                task.done -> colors.text2
                red -> colors.accent
                else -> colors.text
            },
            fontSize = 15.sp,
            textDecoration = if (task.done) TextDecoration.LineThrough else null,
            modifier = Modifier.weight(1f),
        )
        if (task.carry > 0) {
            Text(
                "↻${task.carry}",
                color = if (red) colors.accent else colors.text2,
                fontSize = 11.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clip(CircleShape).background(if (red) colors.accentSoft else colors.chipBg).padding(horizontal = 8.dp, vertical = 2.dp),
            )
        }
    }
}

@Composable
private fun InboxRow(text: String) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(Radius).background(colors.card).padding(horizontal = CardPadding, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        CheckCircle(false, colors.inbox, size = 18)
        Text(text, color = colors.text, fontSize = 14.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun CheckCircle(on: Boolean, color: Color, size: Int = 22) {
    Box(
        Modifier.size(size.dp).clip(CircleShape)
            .then(if (on) Modifier.background(color) else Modifier.border(1.6.dp, color, CircleShape)),
        contentAlignment = Alignment.Center,
    ) {
        if (on) Text("✓", color = Color.White, fontSize = (size * 0.55).sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun AppBadge(size: Int) {
    Box(Modifier.size(size.dp).clip(CircleShape).background(colors.accent), contentAlignment = Alignment.Center) {
        Text("✓", color = Color.White, fontSize = (size * 0.5).sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun Note(text: String, color: Color = colors.text2) {
    Text(text, color = color, fontSize = 14.sp, modifier = Modifier.fillMaxWidth().padding(vertical = SectionGap))
}

@Composable
private fun PrimaryButton(text: String, onClick: () -> Unit) {
    Box(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(10.dp)).background(colors.accent)
            .clickable(role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun IconButton(icon: Int, label: String, onClick: () -> Unit) {
    Box(
        Modifier.size(40.dp).clip(CircleShape).clickable(role = Role.Button, onClickLabel = label, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(icon), contentDescription = label, tint = colors.text2, modifier = Modifier.size(22.dp))
    }
}

// MARK: - 설정 화면

private val syncedFormat = DateTimeFormatter.ofPattern("M월 d일 a h:mm", Locale.KOREAN)

@Composable
fun SettingsScreen(
    state: UiState,
    onBack: () -> Unit,
    onSyncNow: () -> Unit,
    onDisconnect: () -> Unit,
) {
    var confirming by rememberSaveable { mutableStateOf(false) }
    val context = LocalContext.current
    val version = runCatching { context.packageManager.getPackageInfo(context.packageName, 0).versionName }.getOrNull() ?: "?"

    Column(
        Modifier.fillMaxSize().background(colors.background).windowInsetsPadding(WindowInsets.safeDrawing)
            .verticalScroll(rememberScrollState()).padding(Edge),
        verticalArrangement = Arrangement.spacedBy(SectionGap),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            IconButton(R.drawable.ic_back, "뒤로", onBack)
            Text("설정", color = colors.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        }

        SectionTitle("Dropbox")
        Card {
            InfoRow("상태", if (state.problem != null) "문제 있음" else "연결됨", if (state.problem != null) colors.warning else colors.success)
            Divider()
            InfoRow("폴더", "Apps/M3BulletJournal/할일")
            Divider()
            InfoRow(
                "마지막 동기화",
                state.syncedAt?.let { Instant.ofEpochMilli(it).atZone(ZoneId.systemDefault()).format(syncedFormat) } ?: "아직 없음",
            )
            if (state.pendingCount > 0) {
                Divider()
                InfoRow("보낼 것", "${state.pendingCount}개", colors.warning)
            }
            if (state.problem != null) {
                Divider()
                Text(state.problem, color = colors.warning, fontSize = 13.sp, modifier = Modifier.padding(vertical = 10.dp))
            }
            Divider()
            ActionRow(if (state.syncing) "동기화 중…" else "지금 동기화", colors.accent, enabled = !state.syncing, onClick = onSyncNow)
        }

        SectionTitle("앱 정보")
        Card { InfoRow("버전", version) }

        Spacer(Modifier.size(24.dp))
        Card { ActionRow("Dropbox 연결 해제", colors.accent) { confirming = true } }
        Text(
            "이 폰에서만 연결을 끊어요. Dropbox의 파일과 맥 앱은 그대로예요.",
            color = colors.text3, fontSize = 12.sp, modifier = Modifier.padding(horizontal = 4.dp),
        )
    }

    if (confirming) {
        AlertDialog(
            onDismissRequest = { confirming = false },
            containerColor = colors.card,
            title = { Text("Dropbox 연결을 해제할까요?", color = colors.text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold) },
            text = {
                val lost = if (state.pendingCount > 0) "\n\n아직 보내지 못한 ${state.pendingCount}개는 사라져요." else ""
                Text(
                    "다시 쓰려면 Dropbox에 다시 로그인해야 해요.$lost",
                    color = if (state.pendingCount > 0) colors.text else colors.text2, fontSize = 14.sp, lineHeight = 20.sp,
                )
            },
            confirmButton = {
                TextButton(onClick = { confirming = false; onDisconnect() }) {
                    Text("연결 해제", color = colors.accent, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirming = false }) { Text("취소", color = colors.text2) }
            },
        )
    }
}

@Composable
private fun SectionTitle(text: String) {
    Text(text, color = colors.text2, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(start = 4.dp, top = 4.dp))
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().clip(Radius).background(colors.card).padding(horizontal = CardPadding)) { content() }
}

@Composable
private fun Divider() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(colors.line))
}

@Composable
private fun InfoRow(label: String, value: String, valueColor: Color = colors.text) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = colors.text2, fontSize = 15.sp, modifier = Modifier.weight(1f))
        Text(value, color = valueColor, fontSize = 15.sp)
    }
}

@Composable
private fun ActionRow(text: String, color: Color, enabled: Boolean = true, onClick: () -> Unit) {
    Box(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.CenterStart,
    ) {
        Text(text, color = if (enabled) color else colors.text3, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
    }
}
