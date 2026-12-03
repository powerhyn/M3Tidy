import Testing
@testable import BulletCore

@Suite("마감 날짜")
struct DueDateTests {
    @Test func 할일_줄의_마감_날짜를_읽고_쓴다() {
        let source = "- [ ] 보고서 📅 2026-12-05 (↻2)\n- [x] 치과 📅 2026-12-01\n- [ ] 장보기\n"
        let doc = DayDocument(parsing: source)
        #expect(doc.tasks == [
            TaskItem(text: "보고서", carryCount: 2, dueDate: JournalDate(2026, 12, 5)),
            TaskItem(text: "치과", isDone: true, dueDate: JournalDate(2026, 12, 1)),
            TaskItem(text: "장보기"),
        ])
        #expect(doc.serialized() == source)
    }

    @Test func 새로_쓸_때는_마감을_옮김_횟수_앞에_붙인다() {
        var doc = DayDocument()
        doc.append(TaskItem(text: "보고서", carryCount: 1, dueDate: JournalDate(2026, 12, 5)))
        #expect(doc.serialized() == "- [ ] 보고서 📅 2026-12-05 (↻1)\n")
    }

    @Test func 마감_날짜를_바꾸고_없앤다() {
        var doc = DayDocument(parsing: "- [ ] 보고서 (↻1)\n")
        let id = doc.taskEntries[0].id
        doc.setDueDate(JournalDate(2026, 12, 9), for: id)
        #expect(doc.serialized() == "- [ ] 보고서 📅 2026-12-09 (↻1)\n")
        doc.setDueDate(nil, for: id)
        #expect(doc.serialized() == "- [ ] 보고서 (↻1)\n")
    }

    @Test func 잘못된_날짜는_글자_그대로_둔다() {
        let doc = DayDocument(parsing: "- [ ] 기념일 📅 2026-02-30\n- [ ] 📅 2026-12-05\n")
        #expect(doc.tasks.map(\.text) == ["기념일 📅 2026-02-30", "📅 2026-12-05"])
        #expect(doc.tasks.map(\.dueDate) == [nil, nil])
    }

    @Test func 예정과_받은편지함도_마감을_읽는다() {
        let scheduled = ScheduledDocument(parsing: "- [ ] 2026-12-03 | 세금 신고 📅 2026-12-10 (↻1)\n")
        #expect(scheduled.items == [ScheduledItem(date: JournalDate(2026, 12, 3), text: "세금 신고", carryCount: 1, dueDate: JournalDate(2026, 12, 10))])
        #expect(scheduled.serialized() == "- [ ] 2026-12-03 | 세금 신고 📅 2026-12-10 (↻1)\n")

        let inbox = InboxDocument(parsing: "- 우유 📅 2026-12-04\n- [ ] 빵 📅 2026-12-06\n계란")
        #expect(inbox.items.map(\.text) == ["우유", "빵", "계란"])
        #expect(inbox.items.map(\.dueDate) == [JournalDate(2026, 12, 4), JournalDate(2026, 12, 6), nil])
    }

    @Test func 마감_없는_일이_먼저_등록순_그다음_마감이_가까운_순() {
        let items: [TaskItem] = [
            TaskItem(text: "a", dueDate: JournalDate(2026, 12, 9)),
            TaskItem(text: "b"),
            TaskItem(text: "c", dueDate: JournalDate(2026, 12, 4)),
            TaskItem(text: "d"),
            TaskItem(text: "e", dueDate: JournalDate(2026, 12, 4)),
        ]
        #expect(TaskOrdering.sorted(items, due: \.dueDate).map(\.text) == ["b", "d", "c", "e", "a"])
    }

    @Test func 정리하면서_마감_날짜가_따라간다() throws {
        let today = JournalDate(2026, 12, 3)
        var session = ReviewSession(
            today: today,
            lastDay: (JournalDate(2026, 12, 2), DayDocument(parsing: "- [ ] 보고서 📅 2026-12-05\n- [ ] 운동 📅 2026-12-08\n")),
            scheduled: ScheduledDocument(),
            inbox: InboxDocument(parsing: "- 우유 📅 2026-12-04\n"),
            existingToday: nil
        )
        #expect(session.candidates.map(\.dueDate) == [JournalDate(2026, 12, 5), JournalDate(2026, 12, 8), JournalDate(2026, 12, 4)])
        try session.decide(0, .migrate(text: "보고서"))
        try session.decide(1, .postpone(to: JournalDate(2026, 12, 6)))
        try session.decide(2, .addToday)
        session.addNew("새 일", dueDate: JournalDate(2026, 12, 20))
        let outcome = try session.makeOutcome()
        #expect(outcome.addedToday == [
            TaskItem(text: "보고서", carryCount: 1, dueDate: JournalDate(2026, 12, 5)),
            TaskItem(text: "우유", dueDate: JournalDate(2026, 12, 4)),
            TaskItem(text: "새 일", dueDate: JournalDate(2026, 12, 20)),
        ])
        #expect(outcome.addedScheduled == [ScheduledItem(date: JournalDate(2026, 12, 6), text: "운동", carryCount: 1, dueDate: JournalDate(2026, 12, 8))])
    }
}

@Suite("함께 쓰는 설정")
struct SharedSettingsTests {
    @Test func 파일이_없으면_기본값_6시() {
        #expect(SharedSettings(parsing: "").dayStartHour == 6)
    }

    @Test func 시각을_읽고_모르는_줄은_보존한다() {
        let source = "# 메모\nday-start-hour: 4\ntheme: dark\n"
        var settings = SharedSettings(parsing: source)
        #expect(settings.dayStartHour == 4)
        settings.dayStartHour = 5
        #expect(settings.serialized(updating: source) == "# 메모\nday-start-hour: 5\ntheme: dark\n")
    }

    @Test func 범위_밖_값은_무시한다() {
        #expect(SharedSettings(parsing: "day-start-hour: 25").dayStartHour == 6)
        #expect(SharedSettings(parsing: "day-start-hour: 아침").dayStartHour == 6)
    }

    @Test func 새_파일은_머리줄과_함께_만든다() {
        #expect(SharedSettings(dayStartHour: 7).serialized(updating: nil) == "# 불렛저널 설정 (맥·폰이 함께 써요)\nday-start-hour: 7\n")
    }
}
