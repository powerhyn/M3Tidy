import Testing
@testable import BulletCore

private let today = JournalDate(2026, 12, 1)
private let lastDay = JournalDate(2026, 11, 28)

private func makeSession(
    last: String = "- [ ] 보고서 (↻2)\n- [x] 끝난 일\n- [ ] 장보기\n",
    scheduled: String = "- [ ] 2026-11-30 | 세금 신고 (↻1)\n- [ ] 2026-12-05 | 나중 일\n",
    inbox: String = "- 우유\n- 빵\n",
    existingToday: String? = nil
) -> ReviewSession {
    ReviewSession(
        today: today,
        lastDay: (lastDay, DayDocument(parsing: last)),
        scheduled: ScheduledDocument(parsing: scheduled),
        inbox: InboxDocument(parsing: inbox),
        existingToday: existingToday.map(DayDocument.init(parsing:))
    )
}

@Suite("아침 정리 세션")
struct ReviewSessionTests {
    @Test func 정리_대상을_모은다() {
        let s = makeSession()
        #expect(s.candidates.map(\.text) == ["보고서", "장보기", "세금 신고", "우유", "빵"])
        #expect(s.candidates.map(\.source) == [
            .carried(from: lastDay), .carried(from: lastDay), .scheduled(due: JournalDate(2026, 11, 30)), .inbox, .inbox,
        ])
    }

    @Test func 마지막_기록일이_없어도_된다() {
        let s = ReviewSession(today: today, lastDay: nil, scheduled: ScheduledDocument(), inbox: InboxDocument(), existingToday: nil)
        #expect(s.candidates.isEmpty)
        #expect(s.canStartDay)
    }

    @Test func 모든_항목을_처리해야_시작할_수_있다() throws {
        var s = makeSession()
        #expect(!s.canStartDay)
        for c in s.candidates {
            try s.decide(c.id, c.source == .inbox ? .addToday : .drop)
        }
        #expect(s.canStartDay)
        #expect(s.undecidedCount == 0)
    }

    @Test func 결정을_취소하면_다시_미처리() throws {
        var s = makeSession(scheduled: "", inbox: "")
        for c in s.candidates { try s.decide(c.id, .drop) }
        #expect(s.canStartDay)
        s.clearDecision(s.candidates[0].id)
        #expect(!s.canStartDay)
    }

    @Test func 세_번_이상_옮긴_항목은_강조() {
        let s = makeSession(last: "- [ ] 오래됨 (↻3)\n- [ ] 덜됨 (↻2)\n", scheduled: "", inbox: "")
        #expect(s.candidates.map(\.isOverMigrated) == [true, false])
    }

    @Test func 받은편지함에는_옮기기와_미루기를_쓸_수_없다() {
        var s = makeSession()
        let inboxItem = s.candidates.first { $0.source == .inbox }!
        #expect(throws: ReviewError.decisionNotAllowed) { try s.decide(inboxItem.id, .migrate(text: "우유")) }
        #expect(throws: ReviewError.decisionNotAllowed) { try s.decide(inboxItem.id, .postpone(to: today.adding(days: 1))) }
    }

    @Test func 미완료_항목에는_받은편지함_전용_결정을_쓸_수_없다() {
        var s = makeSession()
        let carried = s.candidates[0]
        #expect(throws: ReviewError.decisionNotAllowed) { try s.decide(carried.id, .addToday) }
        #expect(throws: ReviewError.decisionNotAllowed) { try s.decide(carried.id, .markDone) }
    }

    @Test func 빈_문구와_과거_날짜는_거절() {
        var s = makeSession()
        let id = s.candidates[0].id
        #expect(throws: ReviewError.emptyText) { try s.decide(id, .migrate(text: "  ")) }
        #expect(throws: ReviewError.dateNotInFuture) { try s.decide(id, .postpone(to: today)) }
        #expect(throws: ReviewError.emptyText) { try s.decide(id, .split(["가", " "])) }
        #expect(throws: ReviewError.emptyText) { try s.decide(id, .split([])) }
    }

    @Test func 결과를_만든다() throws {
        var s = makeSession(existingToday: "- [ ] 이미 적은 일\n")
        let c = s.candidates
        try s.decide(c[0].id, .migrate(text: "보고서 초안 마무리"))        // 보고서 ↻2 → ↻3, 문구 수정
        try s.decide(c[1].id, .postpone(to: JournalDate(2026, 12, 3)))    // 장보기 → 예정 ↻1
        try s.decide(c[2].id, .split(["서류 모으기", "홈택스 접속"]))        // 세금 신고 → 쪼개기
        try s.decide(c[3].id, .addToday)                                   // 우유
        try s.decide(c[4].id, .markDone)                                   // 빵
        s.addNew("새로 생각난 일")

        let out = try s.makeOutcome()
        #expect(out.today.serialized() == """
        - [ ] 이미 적은 일
        - [ ] 보고서 초안 마무리 (↻3)
        - [ ] 서류 모으기
        - [ ] 홈택스 접속
        - [ ] 우유
        - [x] 빵
        - [ ] 새로 생각난 일

        """)
        #expect(out.scheduled.serialized() == """
        - [ ] 2026-12-03 | 장보기 (↻1)
        - [ ] 2026-12-05 | 나중 일

        """)
        #expect(out.processedInboxItems.map(\.text) == ["우유", "빵"])
    }

    @Test func 예정_항목을_다시_미루면_옮김_횟수가_오른다() throws {
        var s = makeSession(last: "", scheduled: "- [ ] 2026-11-30 | 세금 (↻1)\n", inbox: "")
        try s.decide(s.candidates[0].id, .postpone(to: JournalDate(2026, 12, 10)))
        let out = try s.makeOutcome()
        #expect(out.scheduled.serialized() == "- [ ] 2026-12-10 | 세금 (↻2)\n")
    }

    @Test func 받은편지함_삭제는_기록없이_처리된다() throws {
        var s = makeSession(last: "", scheduled: "", inbox: "- 잘못 넣음\n")
        try s.decide(s.candidates[0].id, .drop)
        let out = try s.makeOutcome()
        #expect(out.today.serialized() == "")
        #expect(out.processedInboxItems.map(\.text) == ["잘못 넣음"])
    }

    @Test func 미처리_항목이_있으면_결과를_만들_수_없다() {
        let s = makeSession()
        #expect(throws: ReviewError.undecidedItems) { try s.makeOutcome() }
    }

    @Test func 진행상황을_저장했다가_복원한다() throws {
        var s = makeSession()
        try s.decide(s.candidates[0].id, .migrate(text: "보고서"))
        s.addNew("새 일")
        let progress = s.progress

        var restored = makeSession()
        restored.restore(progress)
        #expect(restored.decisions == s.decisions)
        #expect(restored.newItems.map(\.text) == ["새 일"])
    }

    @Test func 원본이_바뀌었으면_저장된_진행상황을_버린다() throws {
        var s = makeSession()
        try s.decide(s.candidates[0].id, .drop)
        let progress = s.progress

        var changed = makeSession(inbox: "- 우유\n- 빵\n- 계란\n")
        changed.restore(progress)
        #expect(changed.decisions.isEmpty)
    }
}

@Suite("아침 정리 일정")
struct ReviewScheduleTests {
    @Test func 오늘_정리를_안했으면_필요() {
        var state = ReviewScheduleState()
        #expect(state.needsReview(today: today, now: .init(timeIntervalSince1970: 0)))
        state.markCompleted(on: today)
        #expect(!state.needsReview(today: today, now: .init(timeIntervalSince1970: 0)))
        #expect(state.needsReview(today: today.adding(days: 1), now: .init(timeIntervalSince1970: 0)))
    }

    @Test func 비상_탈출은_하루_한_번_1시간() {
        var state = ReviewScheduleState()
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(state.canSnooze(today: today))
        state.snooze(today: today, now: now)
        #expect(!state.canSnooze(today: today))
        #expect(!state.needsReview(today: today, now: now.addingTimeInterval(59 * 60)))
        #expect(state.needsReview(today: today, now: now.addingTimeInterval(60 * 60)))
        #expect(state.canSnooze(today: today.adding(days: 1)))
    }
}

import Foundation
