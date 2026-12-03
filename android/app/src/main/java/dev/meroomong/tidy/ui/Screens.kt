package dev.meroomong.tidy.ui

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
import androidx.compose.foundation.lazy.itemsIndexed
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
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDefaults
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.TextButton
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalConfiguration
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
import dev.meroomong.tidy.R
import android.content.res.Configuration
import dev.meroomong.tidy.UiState
import dev.meroomong.tidy.core.InboxEntry
import dev.meroomong.tidy.core.Task
import dev.meroomong.tidy.core.TaskOrdering
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

// 간격 기준(맥과 같음): 가장자리 16, 묶음 사이 12, 줄 사이 6, 카드 안쪽 12.
private val Edge = 16.dp
private val SectionGap = 12.dp
private val RowGap = 6.dp
private val CardPadding = 12.dp
private val Radius = RoundedCornerShape(10.dp)

private val colors @Composable get() = LocalTidyColors.current
private val strings @Composable get() = LocalStrings.current

// MARK: - 연결 화면

@Composable
fun ConnectScreen(language: Language, onConnect: () -> Unit, onSetLanguage: (Language) -> Unit) {
    var choosingLanguage by rememberSaveable { mutableStateOf(false) }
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
            Text(strings.appName, color = colors.text, fontSize = 22.sp, fontWeight = FontWeight.Bold)
            Text(strings.connectIntro, color = colors.text2, fontSize = 14.sp, lineHeight = 20.sp)
            Spacer(Modifier.size(4.dp))
            PrimaryButton(strings.connectButton, onConnect)
            Text(
                "${strings.language} · ${language.nativeName}",
                color = colors.text2, fontSize = 13.sp,
                modifier = Modifier.clip(Radius).clickable(role = Role.Button) { choosingLanguage = true }.padding(8.dp),
            )
        }
    }
    if (choosingLanguage) {
        LanguageDialog(language, onDismiss = { choosingLanguage = false }) { choosingLanguage = false; onSetLanguage(it) }
    }
}

// MARK: - 오늘 화면

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TodayScreen(
    state: UiState,
    onRefresh: () -> Unit,
    onToggle: (Task) -> Unit,
    onAdd: (String, LocalDate?) -> Unit,
    onOpenSettings: () -> Unit,
) {
    var showDone by rememberSaveable { mutableStateOf(true) }
    // 마감 없는 일(ASAP)이 먼저 적은 순서대로, 그다음 마감이 가까운 순. 완료는 파일 순서.
    val open = TaskOrdering.sorted(state.tasks.filter { !it.done }) { it.due }
    val done = state.tasks.filter { it.done }
    val inbox = TaskOrdering.sorted(state.inbox) { it.due }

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
            item { AddField(state.today, state.addFocusRequest, onAdd) }
            item { Spacer(Modifier.size(SectionGap - RowGap)) }

            when {
                state.date == null && state.loadedOnce -> item { Note(strings.noDateFile) }
                state.date == null -> item { Note(strings.loading) }
                state.tasks.isEmpty() -> item { Note(strings.noTasks) }
                open.isEmpty() -> item { Note(strings.allDone, colors.success) }
            }

            itemsIndexed(open, key = { i, t -> "o-$i-${t.text}-${t.carry}-${t.due}" }) { _, t -> TaskRow(t, state.today, onToggle) }

            if (done.isNotEmpty()) {
                item {
                    Text(
                        strings.doneHeader(done.size) + " " + if (showDone) "▾" else "▸",
                        color = colors.text2, fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.fillMaxWidth().clickable { showDone = !showDone }.padding(top = SectionGap - RowGap, bottom = 2.dp),
                    )
                }
                if (showDone) {
                    itemsIndexed(done, key = { i, t -> "d-$i-${t.text}-${t.carry}-${t.due}" }) { _, t -> TaskRow(t, state.today, onToggle) }
                }
            }

            if (inbox.isNotEmpty()) {
                item {
                    Column(Modifier.padding(top = SectionGap - RowGap, bottom = 2.dp)) {
                        Text(strings.inboxHeader(inbox.size), color = colors.inbox, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        Text(strings.inboxNote, color = colors.text2, fontSize = 12.sp)
                    }
                }
                items(inbox) { InboxRow(it, state.today) }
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
                state.date == null -> strings.titleTasks
                state.isToday -> strings.titleToday
                else -> strings.titleBeforeReview
            }
            Text(title, color = colors.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            state.date?.let { Text(it.format(strings.dateFormat), color = colors.text2, fontSize = 12.sp) }
        }
        SyncStatus(state)
        IconButton(R.drawable.ic_settings, strings.settings, onOpenSettings)
    }
    if (state.date != null && !state.isToday) {
        Text(
            strings.notReviewed,
            color = colors.warning, fontSize = 12.sp, modifier = Modifier.padding(top = 8.dp),
        )
    }
}

@Composable
private fun SyncStatus(state: UiState) {
    val (text, color) = when {
        state.syncing -> strings.syncing to colors.text2
        state.problem != null -> strings.problem(state.problem) to colors.warning
        state.pendingCount > 0 -> strings.pending(state.pendingCount) to colors.warning
        state.syncedAt != null -> strings.synced to colors.text3
        else -> "" to colors.text3
    }
    Text(text, color = color, fontSize = 11.sp, maxLines = 2, modifier = Modifier.widthIn(max = 170.dp))
}

@Composable
private fun Stats(open: Int, done: Int, inbox: Int) {
    Row(Modifier.fillMaxWidth().clip(Radius).background(colors.card).padding(vertical = CardPadding)) {
        Stat("$open", strings.statOpen, colors.accent, Modifier.weight(1f))
        Stat("$done", strings.statDone, colors.success, Modifier.weight(1f))
        Stat("$inbox", strings.statInbox, if (inbox > 0) colors.inbox else colors.text3, Modifier.weight(1f))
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
private fun AddField(today: LocalDate, focusRequest: Int, onAdd: (String, LocalDate?) -> Unit) {
    val field = rememberTextFieldState()
    val focus = remember { FocusRequester() }
    val keyboard = LocalSoftwareKeyboardController.current
    // 위젯의 + 로 열렸으면 바로 입력하게 한다.
    LaunchedEffect(focusRequest) {
        if (focusRequest > 0) {
            focus.requestFocus()
            keyboard?.show()
        }
    }
    var due by rememberSaveable { mutableStateOf<LocalDate?>(null) }
    var picking by rememberSaveable { mutableStateOf(false) }
    val submit = {
        if (field.text.isNotBlank()) {
            onAdd(field.text.toString(), due)
            field.clearText()
            due = null
        }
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
            modifier = Modifier.weight(1f).focusRequester(focus),
            decorator = { inner ->
                Box {
                    if (field.text.isEmpty()) Text(strings.addPlaceholder, color = colors.text3, fontSize = 16.sp)
                    inner()
                }
            },
        )
        DueButton(due, today) { picking = true }
        if (field.text.isNotBlank()) {
            Text(
                strings.addButton, color = colors.accent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clickable(role = Role.Button, onClick = submit).padding(8.dp),
            )
        }
    }
    if (picking) {
        DuePickerDialog(due, today, onDismiss = { picking = false }) { picked ->
            picking = false
            due = picked
        }
    }
}

/** 추가 입력칸의 마감 칩. 기본은 ASAP, 고르면 그 날짜(오늘·내일·D-N). */
@Composable
private fun DueButton(due: LocalDate?, today: LocalDate, onClick: () -> Unit) {
    val label = due?.let { strings.dueLabel(it, today).first } ?: strings.dueAsap
    Text(
        "📅 $label",
        color = if (due != null) colors.accent else colors.text2,
        fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1,
        modifier = Modifier.clip(CircleShape).background(if (due != null) colors.accentSoft else colors.chipBg)
            .clickable(role = Role.Button, onClickLabel = strings.dueTitle, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp),
    )
}

/** 마감 날짜 고르기. 오늘 이전은 고를 수 없고, "마감 없음(ASAP)"으로 지울 수 있다. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DuePickerDialog(current: LocalDate?, today: LocalDate, onDismiss: () -> Unit, onPick: (LocalDate?) -> Unit) {
    val todayMillis = today.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
    val pickerState = rememberDatePickerState(
        initialSelectedDateMillis = current?.atStartOfDay(ZoneOffset.UTC)?.toInstant()?.toEpochMilli(),
        initialDisplayedMonthMillis = (current ?: today).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
        selectableDates = object : SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long) = utcTimeMillis >= todayMillis
            override fun isSelectableYear(year: Int) = year >= today.year
        },
    )
    // 달력의 월·요일 이름도 앱에서 고른 언어로.
    val config = Configuration(LocalConfiguration.current).apply { setLocale(strings.locale) }
    DatePickerDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(
                enabled = pickerState.selectedDateMillis != null,
                onClick = {
                    pickerState.selectedDateMillis?.let { onPick(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                },
            ) { Text(strings.ok, fontWeight = FontWeight.SemiBold) }
        },
        dismissButton = {
            Row {
                TextButton(onClick = { onPick(null) }) { Text(strings.dueNone, color = colors.text2) }
                TextButton(onClick = onDismiss) { Text(strings.cancel, color = colors.text2) }
            }
        },
        colors = DatePickerDefaults.colors(containerColor = colors.card),
    ) {
        CompositionLocalProvider(LocalConfiguration provides config) {
            DatePicker(
                state = pickerState,
                title = null,
                headline = null,
                showModeToggle = false,
                colors = DatePickerDefaults.colors(containerColor = colors.card),
            )
        }
    }
}

/** 할 일·받은편지함 줄의 마감 칩: 오늘·내일·D-N, 지났으면 빨간색 "N일 지남". */
@Composable
private fun DueChip(due: LocalDate, today: LocalDate, dimmed: Boolean = false) {
    val (label, late) = strings.dueLabel(due, today)
    val red = late && !dimmed
    Text(
        label,
        color = when {
            red -> Color.White
            dimmed -> colors.text3
            else -> colors.text2
        },
        fontSize = 11.sp, fontWeight = FontWeight.SemiBold, maxLines = 1,
        modifier = Modifier.clip(CircleShape).background(if (red) colors.accent else colors.chipBg).padding(horizontal = 8.dp, vertical = 2.dp),
    )
}

@Composable
private fun TaskRow(task: Task, today: LocalDate, onToggle: (Task) -> Unit) {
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
        task.due?.let { DueChip(it, today, dimmed = task.done) }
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
private fun InboxRow(entry: InboxEntry, today: LocalDate) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(Radius).background(colors.card).padding(horizontal = CardPadding, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        CheckCircle(false, colors.inbox, size = 18)
        Text(entry.text, color = colors.text, fontSize = 14.sp, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        entry.due?.let { DueChip(it, today) }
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

@Composable
fun SettingsScreen(
    state: UiState,
    onBack: () -> Unit,
    onSyncNow: () -> Unit,
    onDisconnect: () -> Unit,
    onSetStartHour: (Int) -> Unit,
    onSetLanguage: (Language) -> Unit,
) {
    var confirming by rememberSaveable { mutableStateOf(false) }
    var choosingHour by rememberSaveable { mutableStateOf(false) }
    var choosingLanguage by rememberSaveable { mutableStateOf(false) }
    val context = LocalContext.current
    val version = runCatching { context.packageManager.getPackageInfo(context.packageName, 0).versionName }.getOrNull() ?: "?"

    Column(
        Modifier.fillMaxSize().background(colors.background).windowInsetsPadding(WindowInsets.safeDrawing)
            .verticalScroll(rememberScrollState()).padding(Edge),
        verticalArrangement = Arrangement.spacedBy(SectionGap),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            IconButton(R.drawable.ic_back, strings.back, onBack)
            Text(strings.settings, color = colors.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        }

        SectionTitle(strings.general)
        Card {
            InfoRow(strings.dayStart, strings.hour(state.startHour), colors.accent) { choosingHour = true }
            Divider()
            InfoRow(strings.language, state.language.nativeName, colors.accent) { choosingLanguage = true }
        }
        Text(strings.dayStartNote, color = colors.text3, fontSize = 12.sp, modifier = Modifier.padding(horizontal = 4.dp))

        SectionTitle("Dropbox")
        Card {
            InfoRow(
                strings.status,
                if (state.problem != null) strings.statusProblem else strings.statusConnected,
                if (state.problem != null) colors.warning else colors.success,
            )
            Divider()
            InfoRow(strings.folder, "Apps/M3Tidy/할일")
            Divider()
            InfoRow(
                strings.lastSync,
                state.syncedAt?.let { Instant.ofEpochMilli(it).atZone(ZoneId.systemDefault()).format(strings.syncedFormat) } ?: strings.notYet,
            )
            if (state.pendingCount > 0) {
                Divider()
                InfoRow(strings.toSend, strings.count(state.pendingCount), colors.warning)
            }
            if (state.problem != null) {
                Divider()
                Text(strings.problem(state.problem), color = colors.warning, fontSize = 13.sp, modifier = Modifier.padding(vertical = 10.dp))
            }
            Divider()
            ActionRow(if (state.syncing) strings.syncing else strings.syncNow, colors.accent, enabled = !state.syncing, onClick = onSyncNow)
        }

        SectionTitle(strings.about)
        Card { InfoRow(strings.version, version) }

        Spacer(Modifier.size(24.dp))
        Card { ActionRow(strings.disconnect, colors.accent) { confirming = true } }
        Text(
            strings.disconnectNote,
            color = colors.text3, fontSize = 12.sp, modifier = Modifier.padding(horizontal = 4.dp),
        )
    }

    if (confirming) {
        AlertDialog(
            onDismissRequest = { confirming = false },
            containerColor = colors.card,
            title = { Text(strings.disconnectTitle, color = colors.text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold) },
            text = {
                val lost = if (state.pendingCount > 0) "\n\n" + strings.disconnectLost(state.pendingCount) else ""
                Text(
                    strings.disconnectBody + lost,
                    color = if (state.pendingCount > 0) colors.text else colors.text2, fontSize = 14.sp, lineHeight = 20.sp,
                )
            },
            confirmButton = {
                TextButton(onClick = { confirming = false; onDisconnect() }) {
                    Text(strings.disconnectConfirm, color = colors.accent, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirming = false }) { Text(strings.cancel, color = colors.text2) }
            },
        )
    }

    if (choosingHour) {
        val s = strings
        ChoiceDialog(
            title = strings.dayStart,
            note = strings.dayStartNote,
            options = (0..23).toList(),
            selected = state.startHour,
            label = { s.hour(it) },
            onDismiss = { choosingHour = false },
        ) { choosingHour = false; onSetStartHour(it) }
    }
    if (choosingLanguage) {
        LanguageDialog(state.language, onDismiss = { choosingLanguage = false }) { choosingLanguage = false; onSetLanguage(it) }
    }
}

@Composable
private fun LanguageDialog(current: Language, onDismiss: () -> Unit, onPick: (Language) -> Unit) {
    ChoiceDialog(
        title = strings.language,
        note = null,
        options = Language.entries,
        selected = current,
        label = { it.nativeName },
        onDismiss = onDismiss,
        onPick = onPick,
    )
}

/** 목록에서 하나 고르는 창(하루 시작 시각, 언어). */
@Composable
private fun <T> ChoiceDialog(
    title: String,
    note: String?,
    options: List<T>,
    selected: T,
    label: (T) -> String,
    onDismiss: () -> Unit,
    onPick: (T) -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = colors.card,
        title = { Text(title, color = colors.text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold) },
        text = {
            Column {
                note?.let { Text(it, color = colors.text2, fontSize = 13.sp, modifier = Modifier.padding(bottom = 8.dp)) }
                LazyColumn(Modifier.heightIn(max = 360.dp)) {
                    items(options) { option ->
                        val on = option == selected
                        Row(
                            Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(Radius)
                                .clickable(role = Role.RadioButton) { onPick(option) }
                                .padding(horizontal = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            CheckCircle(on, if (on) colors.accent else colors.text3, size = 18)
                            Text(label(option), color = if (on) colors.accent else colors.text, fontSize = 15.sp,
                                fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal)
                        }
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = { TextButton(onClick = onDismiss) { Text(strings.cancel, color = colors.text2) } },
    )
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
private fun InfoRow(label: String, value: String, valueColor: Color = colors.text, onClick: (() -> Unit)? = null) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).then(if (onClick != null) Modifier.clickable(role = Role.Button, onClick = onClick) else Modifier),
        verticalAlignment = Alignment.CenterVertically,
    ) {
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
