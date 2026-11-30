package dev.meroomong.bulletjournal.core

import java.time.LocalDate
import java.time.ZonedDateTime
import java.time.format.DateTimeParseException

// 맥 앱(BulletCore)과 같은 파일 규칙. 파일이 원본이고, 모르는 줄은 건드리지 않는다.

data class Task(val text: String, val done: Boolean, val carry: Int) {
    /** 3번 이상 옮긴 일은 빨간색으로 강조한다. */
    val overMigrated: Boolean get() = carry >= 3
}

/** `- [ ] 내용 (↻N)` 한 줄. */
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
        if (body.isEmpty()) return null
        return Task(body, done = mark != ' ', carry = carry)
    }

    fun format(task: Task): String =
        "- [" + (if (task.done) "x" else " ") + "] " + task.text + (if (task.carry > 0) " (↻${task.carry})" else "")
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

    /**
     * 같은 문구·옮김 횟수의 항목 중 상태가 다른 첫 번째의 완료 여부를 바꾼다. 그 줄만 다시 쓴다.
     * 이미 그 상태이거나 항목이 없으면 null(올릴 것 없음).
     */
    fun setDone(text: String, task: Task, done: Boolean): String? {
        val lines = splitLines(text).toMutableList()
        for (i in lines.indices) {
            val t = TaskLine.parse(lines[i]) ?: continue
            if (t.text == task.text && t.carry == task.carry && t.done != done) {
                lines[i] = TaskLine.format(t.copy(done = done))
                return joinLines(lines)
            }
        }
        return null
    }
}

/** `받은편지함.md`: 폰에서 새 할 일을 넣는 파일. 형식은 자유롭다. */
object Inbox {
    const val FILE_NAME = "받은편지함.md"

    fun items(text: String): List<String> = splitLines(text).mapNotNull { line ->
        val trimmed = line.trim()
        if (trimmed.isEmpty() || trimmed.startsWith("#")) return@mapNotNull null
        val text = TaskLine.parse(trimmed)?.text
            ?: if (trimmed.length > 1 && trimmed[0] in "-*+" && trimmed[1] == ' ') trimmed.substring(2).trim() else trimmed
        text.ifEmpty { null }
    }

    fun append(text: String?, item: String): String {
        val lines = splitLines(text ?: "").toMutableList()
        while (lines.isNotEmpty() && lines.last().isBlank()) lines.removeAt(lines.lastIndex)
        lines.add("- " + item.trim())
        return joinLines(lines)
    }
}

/** 하루는 06:00에 시작한다. 새벽 1시는 전날. */
object JournalDay {
    private val namePattern = Regex("""^\d{4}-\d{2}-\d{2}\.md$""")

    fun today(now: ZonedDateTime = ZonedDateTime.now(), startHour: Int = 6): LocalDate =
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
            listOf("T", clean(fileName), if (done) "1" else "0", task.carry.toString(), if (task.done) "1" else "0", clean(task.text))
                .joinToString("\t")
    }

    data class Add(val text: String) : PendingOp {
        override val fileName: String get() = Inbox.FILE_NAME
        override fun applyTo(current: String?): String = Inbox.append(current, text)
        override fun encode(): String = "A\t" + clean(text)
    }

    companion object {
        private fun clean(s: String) = s.replace('\t', ' ').replace('\n', ' ')

        fun decode(line: String): PendingOp? {
            val parts = line.split("\t")
            return when {
                parts.size == 2 && parts[0] == "A" -> Add(parts[1])
                parts.size == 6 && parts[0] == "T" -> {
                    val carry = parts[3].toIntOrNull() ?: return null
                    Toggle(parts[1], Task(parts[5], done = parts[4] == "1", carry = carry), done = parts[2] == "1")
                }
                else -> null
            }
        }
    }
}
