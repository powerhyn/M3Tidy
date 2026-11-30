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
import androidx.compose.material3.ExperimentalMaterial3Api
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
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.meroomong.bulletjournal.UiState
import dev.meroomong.bulletjournal.core.Task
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
    onDisconnect: () -> Unit,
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
            item { Header(state) }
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

            item {
                Text(
                    "Dropbox 연결 해제",
                    color = colors.text3, fontSize = 12.sp,
                    modifier = Modifier.padding(top = 24.dp).clickable(role = Role.Button, onClick = onDisconnect).padding(vertical = 8.dp),
                )
            }
        }
    }
}

@Composable
private fun Header(state: UiState) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        AppBadge(32)
        Column(Modifier.weight(1f)) {
            val title = when {
                state.date == null -> "할 일"
                state.isToday -> "오늘"
                else -> "정리 전"
            }
            Text(title, color = colors.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Text(state.date?.format(dateFormat) ?: "", color = colors.text2, fontSize = 12.sp)
        }
        SyncStatus(state)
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
