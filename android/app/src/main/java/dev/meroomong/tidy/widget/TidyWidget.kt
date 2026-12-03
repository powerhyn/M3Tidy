package dev.meroomong.tidy.widget

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.itemsIndexed
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.color.ColorProvider
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import dev.meroomong.tidy.MainActivity
import dev.meroomong.tidy.R
import dev.meroomong.tidy.TidyApp
import dev.meroomong.tidy.core.DayFile
import dev.meroomong.tidy.core.Inbox
import dev.meroomong.tidy.core.JournalDay
import dev.meroomong.tidy.core.Task
import dev.meroomong.tidy.core.TaskOrdering
import dev.meroomong.tidy.ui.Language
import dev.meroomong.tidy.ui.Strings
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * 홈 화면 위젯: 오늘 남은 할 일을 앱과 같은 순서(ASAP 먼저, 그다음 마감 가까운 순)로 보여 준다.
 * 동그라미를 누르면 완료(오프라인이면 쌓아 두었다가 보냄), + 를 누르면 앱의 추가 칸이 열린다.
 * 앱에서 내용이 바뀌면 Repository.onChanged 로 다시 그리고, 30분마다 스스로 동기화한다.
 */
class TidyWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val repo = (context.applicationContext as TidyApp).repository
        provideContent {
            // 내용이 바뀔 때마다 오르는 값을 구독해, 떠 있는 동안에도 다시 그린다.
            val version by repo.changes.collectAsState()
            key(version) { WidgetContent() }
        }
    }
}

class TidyWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = TidyWidget()

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        // 앱 업데이트 직후: 프로세스가 시작되며 TidyApp 이 위젯을 다시 그리고, 최신 내용도 받아 온다.
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            (context.applicationContext as TidyApp).syncInBackground()
        }
    }

    /** 주기 갱신(30분): 최신 내용을 받아 온다. 받으면 onChanged 로 위젯이 다시 그려진다. */
    override fun onUpdate(context: Context, appWidgetManager: android.appwidget.AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        (context.applicationContext as TidyApp).syncInBackground()
    }
}

/** 동그라미를 눌렀을 때: 그 할 일을 완료로 바꾸고 보낸다. */
class ToggleTaskAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val app = context.applicationContext as TidyApp
        val task = Task(
            text = parameters[TextKey] ?: return,
            done = parameters[DoneKey] ?: false,
            carry = parameters[CarryKey] ?: 0,
            due = parameters[DueKey]?.takeIf { it.isNotEmpty() }?.let(LocalDate::parse),
        )
        if (app.repository.toggleLocally(task)) app.syncInBackground()
    }

    companion object {
        val TextKey = ActionParameters.Key<String>("text")
        val DoneKey = ActionParameters.Key<Boolean>("done")
        val CarryKey = ActionParameters.Key<Int>("carry")
        val DueKey = ActionParameters.Key<String>("due")
    }
}

// MARK: - 색 (앱 Theme.kt 와 같은 값, 라이트·다크)

private object WidgetColors {
    val background = ColorProvider(day = Color(0xFFF3F4F6), night = Color(0xFF1B1B1D))
    val card = ColorProvider(day = Color(0xFFFFFFFF), night = Color(0xFF2B2B2E))
    val text = ColorProvider(day = Color(0xFF1F2329), night = Color(0xFFF1F1F3))
    val text2 = ColorProvider(day = Color(0xFF6B7280), night = Color(0xFFA1A1A8))
    val text3 = ColorProvider(day = Color(0xFF9CA3AF), night = Color(0xFF75757C))
    val accent = ColorProvider(day = Color(0xFFD43C27), night = Color(0xFFD9452F))
    val accentSoft = ColorProvider(day = Color(0xFFFDECE9), night = Color(0xFF3A2522))
    val warning = ColorProvider(day = Color(0xFFC2700F), night = Color(0xFFF5AA55))
    val warningSoft = ColorProvider(day = Color(0xFFFCF1E3), night = Color(0xFF3A2E1F))
    val inbox = ColorProvider(day = Color(0xFF137A6D), night = Color(0xFF5AD6C4))
    val success = ColorProvider(day = Color(0xFF1E8A5C), night = Color(0xFF45C98F))
    val chipBg = ColorProvider(day = Color(0xFFF0F1F3), night = Color(0xFF38383C))
    val white = ColorProvider(Color.White)
}

// 간격 기준(앱과 같음): 가장자리 12, 줄 사이 6, 카드 안쪽 10.
private val Edge = 12.dp
private val RowGap = 6.dp

// MARK: - 내용

@Composable
private fun WidgetContent() {
    val context = LocalContext.current
    val repo = (context.applicationContext as TidyApp).repository
    val strings = Language.fromCode(repo.languageCode).strings
    val snapshot = repo.snapshot
    val today = JournalDay.today(startHour = repo.startHour)
    val open = TaskOrdering.sorted(DayFile.tasks(snapshot.dayText).filter { !it.done }) { it.due }
    val inboxCount = Inbox.items(snapshot.inboxText).size
    val openApp = actionStartActivity(Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP))

    Column(
        GlanceModifier.fillMaxSize().appWidgetBackground().background(WidgetColors.background).cornerRadius(16.dp).padding(Edge),
    ) {
        Header(strings, snapshot.date, today, open.size, inboxCount, repo.isConnected, openApp)
        Spacer(GlanceModifier.height(8.dp))
        when {
            !repo.isConnected -> Note(strings.widgetConnect, WidgetColors.text2, openApp)
            snapshot.date == null -> Note(strings.noDateFile, WidgetColors.text2, openApp)
            open.isEmpty() -> Note(strings.allDone, WidgetColors.success, openApp)
            else -> LazyColumn(GlanceModifier.fillMaxWidth()) {
                itemsIndexed(open) { index, task ->
                    Column {
                        TaskRow(task, today, strings)
                        if (index < open.lastIndex) Spacer(GlanceModifier.height(RowGap))
                    }
                }
            }
        }
    }
}

@Composable
private fun Header(
    strings: Strings,
    date: LocalDate?,
    today: LocalDate,
    openCount: Int,
    inboxCount: Int,
    connected: Boolean,
    openApp: androidx.glance.action.Action,
) {
    val context = LocalContext.current
    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(GlanceModifier.defaultWeight().clickable(openApp)) {
            val title = when {
                date == null -> strings.titleTasks
                date == today -> strings.titleToday
                else -> strings.titleBeforeReview
            }
            Text(title, style = TextStyle(color = WidgetColors.text, fontSize = 16.sp, fontWeight = FontWeight.Bold), maxLines = 1)
            val sub = listOfNotNull(
                date?.format(strings.dateFormat),
                if (inboxCount > 0) strings.inboxHeader(inboxCount) else null,
            ).joinToString(" · ")
            if (sub.isNotEmpty()) Text(sub, style = TextStyle(color = WidgetColors.text2, fontSize = 11.sp), maxLines = 1)
        }
        if (connected && date != null) {
            Text(
                strings.widgetLeft(openCount),
                style = TextStyle(color = WidgetColors.accent, fontSize = 12.sp, fontWeight = FontWeight.Bold),
                modifier = GlanceModifier.background(WidgetColors.accentSoft).cornerRadius(10.dp).padding(horizontal = 8.dp, vertical = 3.dp),
            )
            Spacer(GlanceModifier.width(8.dp))
        }
        // + : 앱을 열고 받은편지함 추가 칸에 바로 입력
        Box(
            GlanceModifier.size(30.dp).background(WidgetColors.accent).cornerRadius(15.dp)
                .clickable(
                    actionStartActivity(
                        Intent(context, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
                            .putExtra(MainActivity.EXTRA_FOCUS_ADD, true),
                    ),
                ),
            contentAlignment = Alignment.Center,
        ) {
            Image(ImageProvider(R.drawable.widget_plus), contentDescription = strings.widgetAdd, colorFilter = ColorFilter.tint(WidgetColors.white), modifier = GlanceModifier.size(16.dp))
        }
    }
}

@Composable
private fun TaskRow(task: Task, today: LocalDate, strings: Strings) {
    val red = task.overMigrated
    Row(
        GlanceModifier.fillMaxWidth().background(WidgetColors.card).cornerRadius(10.dp).padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Image(
            ImageProvider(R.drawable.widget_ring),
            contentDescription = strings.widgetCheck,
            colorFilter = ColorFilter.tint(if (red) WidgetColors.accent else WidgetColors.text3),
            modifier = GlanceModifier.size(22.dp).clickable(
                actionRunCallback<ToggleTaskAction>(
                    actionParametersOf(
                        ToggleTaskAction.TextKey to task.text,
                        ToggleTaskAction.DoneKey to task.done,
                        ToggleTaskAction.CarryKey to task.carry,
                        ToggleTaskAction.DueKey to (task.due?.toString() ?: ""),
                    ),
                ),
            ),
        )
        Spacer(GlanceModifier.width(10.dp))
        Text(
            task.text,
            style = TextStyle(color = if (red) WidgetColors.accent else WidgetColors.text, fontSize = 14.sp),
            maxLines = 1,
            modifier = GlanceModifier.defaultWeight(),
        )
        task.due?.let { due ->
            val (label, overdue) = strings.dueLabel(due, today)
            val soon = !overdue && ChronoUnit.DAYS.between(today, due) <= 1
            Spacer(GlanceModifier.width(6.dp))
            Chip(
                label,
                color = if (overdue) WidgetColors.accent else if (soon) WidgetColors.warning else WidgetColors.text2,
                fill = if (overdue) WidgetColors.accentSoft else if (soon) WidgetColors.warningSoft else WidgetColors.chipBg,
            )
        }
        if (task.carry > 0) {
            Spacer(GlanceModifier.width(6.dp))
            Chip("↻${task.carry}", color = if (red) WidgetColors.accent else WidgetColors.text2, fill = if (red) WidgetColors.accentSoft else WidgetColors.chipBg)
        }
    }
}

@Composable
private fun Chip(text: String, color: ColorProvider, fill: ColorProvider) {
    Text(
        text,
        style = TextStyle(color = color, fontSize = 11.sp, fontWeight = FontWeight.Bold),
        maxLines = 1,
        modifier = GlanceModifier.background(fill).cornerRadius(9.dp).padding(horizontal = 7.dp, vertical = 2.dp),
    )
}

@Composable
private fun Note(text: String, color: ColorProvider, onClick: androidx.glance.action.Action) {
    Box(GlanceModifier.fillMaxSize().clickable(onClick), contentAlignment = Alignment.Center) {
        Text(text, style = TextStyle(color = color, fontSize = 13.sp, fontWeight = FontWeight.Medium))
    }
}
