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
        assertEquals(listOf("우유", "빵", "계란", "이미 한 일"), Inbox.items(text))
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
