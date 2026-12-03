package dev.meroomong.bulletjournal.core

import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TaskLineTest {
    @Test fun 할일_줄을_읽는다() {
        assertEquals(Task("보고서 초안 작성", done = false, carry = 2), TaskLine.parse("- [ ] 보고서 초안 작성 (↻2)"))
        assertEquals(Task("치과 예약 전화", done = true, carry = 0), TaskLine.parse("- [x] 치과 예약 전화"))
        assertEquals(Task("운동", done = true, carry = 0), TaskLine.parse("* [X] 운동"))
        assertEquals(Task("들여쓴 항목", done = false, carry = 0), TaskLine.parse("  - [ ] 들여쓴 항목"))
    }

    @Test fun 할일이_아닌_줄() {
        assertNull(TaskLine.parse("# 월요일"))
        assertNull(TaskLine.parse("메모: 우유 두 개"))
        assertNull(TaskLine.parse("- [ ] "))
        assertNull(TaskLine.parse("-[ ] 붙여 씀"))
    }

    @Test fun 줄로_쓴다() {
        assertEquals("- [ ] 새 일", TaskLine.format(Task("새 일", false, 0)))
        assertEquals("- [x] 오래된 일 (↻4)", TaskLine.format(Task("오래된 일", true, 4)))
    }

    @Test fun 세_번_이상_옮기면_강조() {
        assertEquals(true, Task("a", false, 3).overMigrated)
        assertEquals(false, Task("a", false, 2).overMigrated)
    }
}

class DayFileTest {
    private val file = "# 메모\n- [ ] 가 (↻1)\n- [ ] 나\n메모 줄\n- [x] 다\n"

    @Test fun 할일만_골라낸다() {
        assertEquals(listOf("가", "나", "다"), DayFile.tasks(file).map { it.text })
    }

    @Test fun 체크하면_그_줄만_바뀌고_나머지는_그대로() {
        assertEquals(
            "# 메모\n- [x] 가 (↻1)\n- [ ] 나\n메모 줄\n- [x] 다\n",
            DayFile.setDone(file, Task("가", false, 1), done = true),
        )
    }

    @Test fun 체크_해제() {
        assertEquals(
            "# 메모\n- [ ] 가 (↻1)\n- [ ] 나\n메모 줄\n- [ ] 다\n",
            DayFile.setDone(file, Task("다", true, 0), done = false),
        )
    }

    @Test fun 이미_반영됐거나_없으면_null() {
        assertNull(DayFile.setDone(file, Task("다", true, 0), done = true))
        assertNull(DayFile.setDone(file, Task("없는 일", false, 0), done = true))
    }
}

class InboxTest {
    @Test fun 형식이_자유롭다() {
        val text = "# 받은편지함\n- [ ] 우유\n- 빵\n\n계란\n* [x] 이미 한 일\n"
        assertEquals(listOf("우유", "빵", "계란", "이미 한 일"), Inbox.items(text).map { it.text })
    }

    @Test fun 맨_끝에_추가한다() {
        assertEquals("- 우유\n- 빵\n", Inbox.append("- 우유\n", "빵"))
        assertEquals("- 빵\n", Inbox.append(null, "  빵  "))
        assertEquals("- 우유\n- 빵\n", Inbox.append("- 우유\n\n\n", "빵"))
        assertEquals("- 우유\n- 빵\n", Inbox.append("- 우유", "빵"))
    }
}

class JournalDayTest {
    private val seoul = ZoneId.of("Asia/Seoul")
    private fun at(h: Int, m: Int = 0) = ZonedDateTime.of(2026, 12, 1, h, m, 0, 0, seoul)

    @Test fun 새벽_6시_전은_전날() {
        assertEquals(LocalDate.of(2026, 11, 30), JournalDay.today(at(5, 59)))
        assertEquals(LocalDate.of(2026, 12, 1), JournalDay.today(at(6, 0)))
    }

    @Test fun 날짜_파일_이름() {
        assertEquals("2026-03-05.md", JournalDay.fileName(LocalDate.of(2026, 3, 5)))
        assertEquals(LocalDate.of(2026, 3, 5), JournalDay.dateOf("2026-03-05.md"))
        assertNull(JournalDay.dateOf("예정.md"))
        assertNull(JournalDay.dateOf("2026-02-30.md"))
    }

    @Test fun 오늘_파일이_없으면_가장_최근_날() {
        val names = listOf("2026-11-28.md", "2026-11-29.md", "2026-12-02.md", "받은편지함.md")
        assertEquals(LocalDate.of(2026, 11, 29), JournalDay.pickDisplay(names, LocalDate.of(2026, 12, 1)))
        assertEquals(LocalDate.of(2026, 12, 2), JournalDay.pickDisplay(names, LocalDate.of(2026, 12, 2)))
        assertNull(JournalDay.pickDisplay(listOf("받은편지함.md"), LocalDate.of(2026, 12, 1)))
    }
}

class PendingOpTest {
    @Test fun 저장했다가_복원한다() {
        val ops = listOf(
            PendingOp.Toggle("2026-12-01.md", Task("탭\t들어간 일", false, 2), done = true),
            PendingOp.Add("우유 사기"),
        )
        val restored = ops.map { PendingOp.decode(it.encode()) }
        assertEquals(
            listOf(PendingOp.Toggle("2026-12-01.md", Task("탭 들어간 일", false, 2), done = true), PendingOp.Add("우유 사기")),
            restored,
        )
    }

    @Test fun 망가진_줄은_무시() {
        assertNull(PendingOp.decode("??"))
    }

    @Test fun 적용하면_새_내용() {
        assertEquals("- [x] 가\n", PendingOp.Toggle("a.md", Task("가", false, 0), true).applyTo("- [ ] 가\n"))
        assertNull(PendingOp.Toggle("a.md", Task("가", false, 0), true).applyTo(null))
        assertEquals("- 우유\n", PendingOp.Add("우유").applyTo(null))
        assertEquals(Inbox.FILE_NAME, PendingOp.Add("우유").fileName)
    }
}

class DueDateTest {
    private val d5 = LocalDate.of(2026, 12, 5)

    @Test fun 마감_날짜를_읽고_쓴다() {
        assertEquals(Task("보고서", false, 2, d5), TaskLine.parse("- [ ] 보고서 📅 2026-12-05 (↻2)"))
        assertEquals(Task("치과", true, 0, d5), TaskLine.parse("- [x] 치과 📅 2026-12-05"))
        assertEquals("- [ ] 보고서 📅 2026-12-05 (↻1)", TaskLine.format(Task("보고서", false, 1, d5)))
        assertEquals("- [ ] 보고서", TaskLine.format(Task("보고서", false, 0)))
    }

    @Test fun 잘못된_날짜나_빈_본문은_글자_그대로() {
        assertEquals(Task("기념일 📅 2026-02-30", false, 0), TaskLine.parse("- [ ] 기념일 📅 2026-02-30"))
        assertEquals(Task("📅 2026-12-05", false, 0), TaskLine.parse("- [ ] 📅 2026-12-05"))
    }

    @Test fun 체크하면_체크_칸만_바뀐다() {
        val file = "- [ ] 보고서 📅 2026-12-05 (↻1)\n- [ ] 보고서 (↻1)\n"
        assertEquals(
            "- [ ] 보고서 📅 2026-12-05 (↻1)\n- [x] 보고서 (↻1)\n",
            DayFile.setDone(file, Task("보고서", false, 1), done = true),
        )
        assertEquals(
            "- [x] 보고서 📅 2026-12-05 (↻1)\n- [ ] 보고서 (↻1)\n",
            DayFile.setDone(file, Task("보고서", false, 1, d5), done = true),
        )
    }

    @Test fun 받은편지함의_마감() {
        val items = Inbox.items("- 우유 📅 2026-12-04\n- [ ] 빵 📅 2026-12-06\n계란\n")
        assertEquals(
            listOf(InboxEntry("우유", LocalDate.of(2026, 12, 4)), InboxEntry("빵", LocalDate.of(2026, 12, 6)), InboxEntry("계란")),
            items,
        )
        assertEquals("- 우유\n- 빵 📅 2026-12-05\n", Inbox.append("- 우유\n", "빵", d5))
    }

    @Test fun 마감_없는_일이_먼저_등록순_그다음_마감이_가까운_순() {
        val items = listOf(
            Task("a", false, 0, LocalDate.of(2026, 12, 9)),
            Task("b", false, 0),
            Task("c", false, 0, LocalDate.of(2026, 12, 4)),
            Task("d", false, 0),
            Task("e", false, 0, LocalDate.of(2026, 12, 4)),
        )
        assertEquals(listOf("b", "d", "c", "e", "a"), TaskOrdering.sorted(items) { it.due }.map { it.text })
    }
}

class SharedSettingsTest {
    @Test fun 파일이_없으면_기본값_6시() {
        assertEquals(6, SharedSettings.parse("").dayStartHour)
    }

    @Test fun 시각을_읽고_모르는_줄은_보존한다() {
        val source = "# 메모\nday-start-hour: 4\ntheme: dark\n"
        assertEquals(4, SharedSettings.parse(source).dayStartHour)
        assertEquals("# 메모\nday-start-hour: 5\ntheme: dark\n", SharedSettings(5).serialized(source))
    }

    @Test fun 범위_밖_값은_무시한다() {
        assertEquals(6, SharedSettings.parse("day-start-hour: 25").dayStartHour)
        assertEquals(6, SharedSettings.parse("day-start-hour: 아침").dayStartHour)
    }

    @Test fun 새_파일은_머리줄과_함께_만든다() {
        assertEquals("# 불렛저널 설정 (맥·폰이 함께 써요)\nday-start-hour: 7\n", SharedSettings(7).serialized(null))
    }

    @Test fun 하루_시작_시각을_바꾼다() {
        val seoul = ZoneId.of("Asia/Seoul")
        val at = ZonedDateTime.of(2026, 12, 1, 4, 30, 0, 0, seoul)
        assertEquals(LocalDate.of(2026, 12, 1), JournalDay.today(at, startHour = 4))
        assertEquals(LocalDate.of(2026, 11, 30), JournalDay.today(at, startHour = 5))
    }
}

class PendingOpCompatTest {
    @Test fun 옛_형식도_읽는다() {
        assertEquals(PendingOp.Add("우유"), PendingOp.decode("A\t우유"))
        assertEquals(
            PendingOp.Toggle("2026-12-01.md", Task("가", false, 1), done = true),
            PendingOp.decode("T\t2026-12-01.md\t1\t1\t0\t가"),
        )
    }

    @Test fun 마감과_설정_변경을_저장했다가_복원한다() {
        val d = LocalDate.of(2026, 12, 5)
        val ops = listOf(
            PendingOp.Add("우유", d),
            PendingOp.Toggle("2026-12-01.md", Task("가", false, 1, d), done = true),
            PendingOp.SetStartHour(4),
        )
        assertEquals(ops, ops.map { PendingOp.decode(it.encode()) })
        assertNull(PendingOp.decode("H\t24"))
    }

    @Test fun 설정_변경을_적용한다() {
        assertEquals(SharedSettings.FILE_NAME, PendingOp.SetStartHour(4).fileName)
        assertEquals("# 불렛저널 설정 (맥·폰이 함께 써요)\nday-start-hour: 4\n", PendingOp.SetStartHour(4).applyTo(null))
        assertEquals("x: 1\nday-start-hour: 4\n", PendingOp.SetStartHour(4).applyTo("x: 1\nday-start-hour: 6\n"))
        assertNull(PendingOp.SetStartHour(4).applyTo("day-start-hour: 4\n"))
    }
}
