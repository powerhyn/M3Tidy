package dev.meroomong.bulletjournal.core

import java.time.LocalDate
import java.time.ZonedDateTime
import java.time.format.DateTimeParseException

// 맥 앱(BulletCore)과 같은 파일 규칙. 파일이 원본이고, 모르는 줄은 건드리지 않는다.

data class Task(val text: String, val done: Boolean, val carry: Int, val due: LocalDate? = null) {
    /** 3번 이상 옮긴 일은 빨간색으로 강조한다. */
    val overMigrated: Boolean get() = carry >= 3
}

/** 마감 날짜 표기 `📅 YYYY-MM-DD`. 내용 끝(옮김 횟수 앞)에 붙는다. 없으면 ASAP. */
object DueMark {
    const val SYMBOL = "📅"
    private val regex = Regex("""\s*📅\s*(\d{4}-\d{2}-\d{2})$""")

    /** 내용 끝의 마감 표기를 떼어 낸다. 날짜가 올바르지 않거나 본문이 비면 글자 그대로 둔다. */
    fun split(text: String): Pair<String, LocalDate?> {
        val match = regex.find(text) ?: return text to null
        val date = parseDate(match.groupValues[1]) ?: return text to null
        val rest = text.substring(0, match.range.first).trim()
        return if (rest.isEmpty()) text to null else rest to date
    }

    fun append(due: LocalDate?, text: String): String = if (due == null) text else "$text $SYMBOL $due"

    private fun parseDate(s: String): LocalDate? = try {
        LocalDate.parse(s)
    } catch (e: DateTimeParseException) {
        null
    }
}

/** 화면 순서: 마감 없는 일(ASAP)이 먼저 적은 순서대로, 그다음 마감이 가까운 순(같으면 적은 순). 파일 순서는 그대로. */
object TaskOrdering {
    fun <T> sorted(items: List<T>, due: (T) -> LocalDate?): List<T> =
        items.withIndex().sortedWith(
            compareBy<IndexedValue<T>>({ due(it.value) != null }, { due(it.value) }, { it.index }),
        ).map { it.value }
}

/** `- [ ] 내용 📅 YYYY-MM-DD (↻N)` 한 줄. */
object TaskLine {
    private val carryRegex = Regex("""\s*\(↻(\d+)\)$""")

    fun parse(line: String): Task? {
        var rest = line.trimStart(' ', '\t')
        if (rest.isEmpty() || rest[0] !in "-*+") return null
        rest = rest.substring(1)
        if (!rest.startsWith(" ")) return null
        rest = rest.trimStart(' ')
        if (rest.length < 3 || rest[0] != '[' || rest[2] != ']') return null
        val mark = rest[1]
        if (mark != ' ' && mark != 'x' && mark != 'X') return null
        rest = rest.substring(3)
        if (rest.isNotEmpty() && rest[0] != ' ') return null
        var body = rest.trim()
        var carry = 0
        carryRegex.find(body)?.let {
            carry = it.groupValues[1].toInt()
            body = body.substring(0, it.range.first)
        }
        val (text, due) = DueMark.split(body)
        if (text.isEmpty()) return null
        return Task(text, done = mark != ' ', carry = carry, due = due)
    }

    fun format(task: Task): String =
        "- [" + (if (task.done) "x" else " ") + "] " + DueMark.append(task.due, task.text) +
            (if (task.carry > 0) " (↻${task.carry})" else "")
}

internal fun splitLines(text: String): List<String> {
    val lines = text.replace("\r\n", "\n").split("\n").toMutableList()
    if (lines.isNotEmpty() && lines.last() == "") lines.removeAt(lines.lastIndex)
    return lines
}

internal fun joinLines(lines: List<String>): String = if (lines.isEmpty()) "" else lines.joinToString("\n") + "\n"

/** 날짜 파일(`YYYY-MM-DD.md`). */
object DayFile {
    fun tasks(text: String): List<Task> = splitLines(text).mapNotNull(TaskLine::parse)

    private val checkbox = Regex("""\[[ xX]]""")

    /**
     * 같은 문구·옮김 횟수·마감의 항목 중 상태가 다른 첫 번째의 완료 여부를 바꾼다.
     * 그 줄의 체크 칸만 바꾸고 나머지 글자는 그대로 둔다.
     * 이미 그 상태이거나 항목이 없으면 null(올릴 것 없음).
     */
    fun setDone(text: String, task: Task, done: Boolean): String? {
        val lines = splitLines(text).toMutableList()
        for (i in lines.indices) {
            val t = TaskLine.parse(lines[i]) ?: continue
            if (t.text == task.text && t.carry == task.carry && t.due == task.due && t.done != done) {
                lines[i] = checkbox.replaceFirst(lines[i], if (done) "[x]" else "[ ]")
                return joinLines(lines)
            }
        }
        return null
    }
}

/** `받은편지함.md`: 폰에서 새 할 일을 넣는 파일. 형식은 자유롭다. */
data class InboxEntry(val text: String, val due: LocalDate? = null)

object Inbox {
    const val FILE_NAME = "받은편지함.md"

    fun items(text: String): List<InboxEntry> = splitLines(text).mapNotNull { line ->
        val trimmed = line.trim()
        if (trimmed.isEmpty() || trimmed.startsWith("#")) return@mapNotNull null
        val raw = TaskLine.parse(trimmed)?.let { DueMark.append(it.due, it.text) }
            ?: if (trimmed.length > 1 && trimmed[0] in "-*+" && trimmed[1] == ' ') trimmed.substring(2).trim() else trimmed
        val (body, due) = DueMark.split(raw)
        if (body.isEmpty()) null else InboxEntry(body, due)
    }

    fun append(text: String?, item: String, due: LocalDate? = null): String {
        val lines = splitLines(text ?: "").toMutableList()
        while (lines.isNotEmpty() && lines.last().isBlank()) lines.removeAt(lines.lastIndex)
        lines.add("- " + DueMark.append(due, item.trim()))
        return joinLines(lines)
    }
}

/**
 * 맥·폰이 함께 쓰는 설정 파일 `설정.md`(맥 BulletCore SharedSettings와 같은 형식).
 * `키: 값` 줄. 모르는 줄은 그대로 둔다.
 */
data class SharedSettings(val dayStartHour: Int = DEFAULT_DAY_START_HOUR) {
    /** [current](지금 파일 내용)에서 아는 키의 줄만 바꾸고, 없으면 덧붙인다. */
    fun serialized(current: String?): String {
        val lines = splitLines(current ?: "").toMutableList()
        val value = "$DAY_START_KEY: $dayStartHour"
        val i = lines.indexOfFirst { pair(it)?.first == DAY_START_KEY }
        if (i >= 0) {
            lines[i] = value
        } else {
            if (lines.isEmpty()) lines.add(HEADER)
            lines.add(value)
        }
        return joinLines(lines)
    }

    companion object {
        const val FILE_NAME = "설정.md"
        const val DEFAULT_DAY_START_HOUR = 6
        const val HEADER = "# 불렛저널 설정 (맥·폰이 함께 써요)"
        private const val DAY_START_KEY = "day-start-hour"

        fun parse(text: String): SharedSettings {
            var hour = DEFAULT_DAY_START_HOUR
            for (line in splitLines(text)) {
                val (key, value) = pair(line) ?: continue
                if (key != DAY_START_KEY) continue
                value.toIntOrNull()?.takeIf { it in 0..23 }?.let { hour = it }
            }
            return SharedSettings(hour)
        }

        private fun pair(line: String): Pair<String, String>? {
            val trimmed = line.trim()
            if (trimmed.startsWith("#")) return null
            val colon = trimmed.indexOf(':')
            if (colon < 0) return null
            val key = trimmed.substring(0, colon).trim().lowercase()
            return if (key.isEmpty()) null else key to trimmed.substring(colon + 1).trim()
        }
    }
}

/** 하루는 06:00에 시작한다. 새벽 1시는 전날. */
object JournalDay {
    private val namePattern = Regex("""^\d{4}-\d{2}-\d{2}\.md$""")

    fun today(now: ZonedDateTime = ZonedDateTime.now(), startHour: Int = SharedSettings.DEFAULT_DAY_START_HOUR): LocalDate =
        if (now.hour < startHour) now.toLocalDate().minusDays(1) else now.toLocalDate()

    fun fileName(date: LocalDate): String = "$date.md"

    fun dateOf(name: String): LocalDate? {
        if (!namePattern.matches(name)) return null
        return try {
            LocalDate.parse(name.removeSuffix(".md"))
        } catch (e: DateTimeParseException) {
            null
        }
    }

    /** 오늘 파일이 있으면 오늘, 없으면(맥에서 아직 정리 전) 오늘 이전 가장 최근 날. */
    fun pickDisplay(names: Collection<String>, today: LocalDate): LocalDate? =
        names.mapNotNull(::dateOf).filter { it <= today }.maxOrNull()
}

/** 오프라인일 때 폰에 쌓아 두는 할 일. 연결되면 순서대로 보낸다. */
sealed interface PendingOp {
    val fileName: String

    /** 현재 내용에 적용한 새 내용. 올릴 것이 없으면 null. */
    fun applyTo(current: String?): String?
    fun encode(): String

    data class Toggle(override val fileName: String, val task: Task, val done: Boolean) : PendingOp {
        override fun applyTo(current: String?): String? = current?.let { DayFile.setDone(it, task, done) }
        override fun encode(): String =
            listOf(
                "T", clean(fileName), if (done) "1" else "0", task.carry.toString(), if (task.done) "1" else "0", clean(task.text),
                task.due?.toString().orEmpty(),
            ).joinToString("\t")
    }

    data class Add(val text: String, val due: LocalDate? = null) : PendingOp {
        override val fileName: String get() = Inbox.FILE_NAME
        override fun applyTo(current: String?): String = Inbox.append(current, text, due)
        override fun encode(): String = "A\t" + clean(text) + "\t" + due?.toString().orEmpty()
    }

    /** `설정.md`의 하루 시작 시각을 바꾼다(파일이 없으면 만든다). */
    data class SetStartHour(val hour: Int) : PendingOp {
        override val fileName: String get() = SharedSettings.FILE_NAME
        override fun applyTo(current: String?): String? =
            SharedSettings(hour).serialized(current).takeIf { it != current }
        override fun encode(): String = "H\t$hour"
    }

    companion object {
        private fun clean(s: String) = s.replace('\t', ' ').replace('\n', ' ')

        private fun date(s: String?): LocalDate? = s?.takeIf { it.isNotEmpty() }?.let {
            try {
                LocalDate.parse(it)
            } catch (e: DateTimeParseException) {
                null
            }
        }

        /** 옛 형식(마감 칸 없음)도 읽는다. */
        fun decode(line: String): PendingOp? {
            val parts = line.split("\t")
            return when {
                (parts.size == 2 || parts.size == 3) && parts[0] == "A" -> Add(parts[1], date(parts.getOrNull(2)))
                (parts.size == 6 || parts.size == 7) && parts[0] == "T" -> {
                    val carry = parts[3].toIntOrNull() ?: return null
                    Toggle(parts[1], Task(parts[5], done = parts[4] == "1", carry = carry, due = date(parts.getOrNull(6))), done = parts[2] == "1")
                }
                parts.size == 2 && parts[0] == "H" -> parts[1].toIntOrNull()?.takeIf { it in 0..23 }?.let(::SetStartHour)
                else -> null
            }
        }
    }
}
