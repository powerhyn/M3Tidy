import Testing
@testable import BulletCore

@Suite("날짜 파일 파싱·직렬화")
struct DayDocumentTests {
    @Test func 할일_줄을_읽는다() {
        let doc = DayDocument(parsing: """
        - [ ] 보고서 초안 작성 (↻2)
        - [x] 치과 예약 전화
        """)
        #expect(doc.tasks == [
            TaskItem(text: "보고서 초안 작성", isDone: false, carryCount: 2),
            TaskItem(text: "치과 예약 전화", isDone: true, carryCount: 0),
        ])
    }

    @Test func 대문자_X와_별표_목록도_읽는다() {
        let doc = DayDocument(parsing: "* [X] 운동\n  - [ ] 들여쓴 항목")
        #expect(doc.tasks.map(\.isDone) == [true, false])
        #expect(doc.tasks.map(\.text) == ["운동", "들여쓴 항목"])
    }

    @Test func 모르는_줄은_그대로_보존한다() {
        let source = "# 월요일\n- [ ] 장보기\n메모: 우유 두 개\n\n- [x] 청소 (↻1)\n"
        let doc = DayDocument(parsing: source)
        #expect(doc.tasks.count == 2)
        #expect(doc.serialized() == source)
    }

    @Test func 옮김_횟수가_0이면_표시하지_않는다() {
        var doc = DayDocument()
        doc.append(TaskItem(text: "새 일", isDone: false, carryCount: 0))
        doc.append(TaskItem(text: "오래된 일", isDone: true, carryCount: 4))
        #expect(doc.serialized() == "- [ ] 새 일\n- [x] 오래된 일 (↻4)\n")
    }

    @Test func 완료_표시와_문구_수정() {
        var doc = DayDocument(parsing: "- [ ] 하나 (↻1)\n- [ ] 둘\n")
        let first = doc.taskEntries[0].id
        doc.setDone(true, for: first)
        doc.setText("하나 고침", for: first)
        #expect(doc.serialized() == "- [x] 하나 고침 (↻1)\n- [ ] 둘\n")
    }

    @Test func 미완료_항목만_골라낸다() {
        let doc = DayDocument(parsing: "- [x] 끝\n- [ ] 남음 (↻3)\n")
        #expect(doc.unfinishedTasks == [TaskItem(text: "남음", isDone: false, carryCount: 3)])
    }

    @Test func 빈_문서는_빈_문자열() {
        #expect(DayDocument(parsing: "").serialized() == "")
        #expect(DayDocument(parsing: "").tasks.isEmpty)
    }
}

@Suite("예정 파일")
struct ScheduledDocumentTests {
    @Test func 날짜와_내용을_읽는다() {
        let doc = ScheduledDocument(parsing: "- [ ] 2026-12-03 | 세금 신고 (↻2)\n")
        #expect(doc.items == [ScheduledItem(date: JournalDate(2026, 12, 3), text: "세금 신고", carryCount: 2)])
    }

    @Test func 오늘_이전과_오늘_항목만_도래한다() {
        let doc = ScheduledDocument(parsing: """
        - [ ] 2026-11-29 | 지난 일
        - [ ] 2026-11-30 | 오늘 일
        - [ ] 2026-12-01 | 내일 일
        """)
        let due = doc.dueEntries(on: JournalDate(2026, 11, 30)).map(\.item.text)
        #expect(due == ["지난 일", "오늘 일"])
    }

    @Test func 추가하면_날짜순으로_정렬된_위치에_들어간다() {
        var doc = ScheduledDocument(parsing: "- [ ] 2026-12-01 | 가\n- [ ] 2026-12-10 | 다\n")
        doc.add(ScheduledItem(date: JournalDate(2026, 12, 5), text: "나", carryCount: 1))
        #expect(doc.serialized() == """
        - [ ] 2026-12-01 | 가
        - [ ] 2026-12-05 | 나 (↻1)
        - [ ] 2026-12-10 | 다

        """)
    }

    @Test func 제거하고_모르는_줄은_보존() {
        var doc = ScheduledDocument(parsing: "# 예정\n- [ ] 2026-12-01 | 가\n")
        doc.remove(ids: [doc.entries[0].id])
        #expect(doc.serialized() == "# 예정\n")
    }
}

@Suite("받은편지함")
struct InboxTests {
    @Test func 형식이_자유롭다() {
        let inbox = InboxDocument(parsing: """
        # 받은편지함
        - [ ] 우유 사기
        - 빵 사기

        계란 사기
        * [x] 이미 한 일
        """)
        #expect(inbox.items.map(\.text) == ["우유 사기", "빵 사기", "계란 사기", "이미 한 일"])
    }

    @Test func 처리한_줄만_지우고_새로_들어온_줄은_남긴다() {
        let seen = InboxDocument(parsing: "- 우유\n- 빵\n")
        // 처리하는 사이 폰에서 "계란"이 추가되었다.
        let current = "- 우유\n- 빵\n- 계란\n"
        let result = InboxDocument.removing(seen.items, from: current)
        #expect(result == "- 계란\n")
    }

    @Test func 같은_내용이_두_줄이면_처리한_개수만큼만_지운다() {
        let seen = InboxDocument(parsing: "- 우유\n")
        let result = InboxDocument.removing(seen.items, from: "- 우유\n- 우유\n")
        #expect(result == "- 우유\n")
    }

    @Test func 모두_처리하면_빈_파일() {
        let seen = InboxDocument(parsing: "# 받은편지함\n- 우유\n\n")
        #expect(InboxDocument.removing(seen.items, from: "# 받은편지함\n- 우유\n\n") == "# 받은편지함\n")
    }

    @Test func 줄_앞뒤_공백_차이는_같은_줄로_본다() {
        let seen = InboxDocument(parsing: "- 우유 \n")
        #expect(InboxDocument.removing(seen.items, from: "- 우유\r\n") == "")
    }
}
