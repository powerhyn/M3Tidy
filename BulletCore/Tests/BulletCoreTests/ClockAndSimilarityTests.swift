import Foundation
import Testing
@testable import BulletCore

private let seoul: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return c
}()

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
    seoul.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

@Suite("기록일 경계")
struct JournalClockTests {
    let clock = JournalClock(startHour: 6, calendar: seoul)

    @Test func 새벽_1시는_전날() {
        #expect(clock.journalDate(for: date(2026, 12, 1, 1)) == JournalDate(2026, 11, 30))
    }

    @Test func 새벽_5시_59분은_전날_6시는_오늘() {
        #expect(clock.journalDate(for: date(2026, 12, 1, 5, 59)) == JournalDate(2026, 11, 30))
        #expect(clock.journalDate(for: date(2026, 12, 1, 6, 0)) == JournalDate(2026, 12, 1))
    }

    @Test func 월초_연초도_넘어간다() {
        #expect(clock.journalDate(for: date(2027, 1, 1, 3)) == JournalDate(2026, 12, 31))
    }

    @Test func 다음_경계_시각() {
        #expect(clock.nextBoundary(after: date(2026, 12, 1, 23)) == date(2026, 12, 2, 6))
        #expect(clock.nextBoundary(after: date(2026, 12, 2, 2)) == date(2026, 12, 2, 6))
        #expect(clock.nextBoundary(after: date(2026, 12, 2, 6)) == date(2026, 12, 3, 6))
    }
}

@Suite("기록일 값")
struct JournalDateTests {
    @Test func 문자열_변환() {
        #expect(JournalDate(2026, 3, 5).description == "2026-03-05")
        #expect(JournalDate(string: "2026-03-05") == JournalDate(2026, 3, 5))
        #expect(JournalDate(string: "2026-13-05") == nil)
        #expect(JournalDate(string: "2026-02-30") == nil)
        #expect(JournalDate(string: "메모") == nil)
    }

    @Test func 날짜_더하기() {
        #expect(JournalDate(2026, 12, 31).adding(days: 1) == JournalDate(2027, 1, 1))
        #expect(JournalDate(2026, 3, 1).adding(days: -1) == JournalDate(2026, 2, 28))
    }
}

@Suite("베껴 쓰기 유사도")
struct SimilarityTests {
    @Test func 똑같으면_통과() {
        #expect(Similarity.passes(original: "보고서 초안 작성", typed: "보고서 초안 작성", threshold: 0.8))
    }

    @Test func 띄어쓰기와_문장부호는_무시() {
        #expect(Similarity.ratio("보고서 초안, 작성!", "보고서초안작성") == 1.0)
    }

    @Test func 한글_자모_하나_오타는_통과() {
        // "작성" → "잣성": 자모 1개 차이
        #expect(Similarity.passes(original: "치과 예약 전화", typed: "치과 예약 전하", threshold: 0.8))
        #expect(Similarity.passes(original: "보고서 초안 작성", typed: "보고서 초안 잣성", threshold: 0.8))
    }

    @Test func 전혀_다른_문장은_실패() {
        #expect(!Similarity.passes(original: "보고서 초안 작성", typed: "장보기", threshold: 0.8))
    }

    @Test func 빈_입력은_실패() {
        #expect(!Similarity.passes(original: "보고서", typed: "   ", threshold: 0.8))
    }

    @Test func 영문은_대소문자를_무시() {
        #expect(Similarity.ratio("Call Bob", "call bob") == 1.0)
    }

    @Test func 한글_조합형_완성형_차이를_무시() {
        let nfd = "작성".decomposedStringWithCanonicalMapping
        #expect(Similarity.ratio("작성", nfd) == 1.0)
    }
}
