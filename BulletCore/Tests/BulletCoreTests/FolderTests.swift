import Foundation
import Testing
@testable import BulletCore

private func tempRoot() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("BulletCoreTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Suite("로컬 폴더")
struct JournalFolderTests {
    @Test func 쓰고_읽는다() throws {
        let folder = try JournalFolder(root: tempRoot())
        try folder.write("예정.md", "- [ ] 2026-12-01 | 가\n")
        #expect(try folder.read("예정.md") == "- [ ] 2026-12-01 | 가\n")
        #expect(try folder.read("없는파일.md") == nil)
    }

    @Test func 폴더_밖으로_나가는_경로는_거부() throws {
        let folder = try JournalFolder(root: tempRoot())
        #expect(throws: JournalFolderError.pathOutsideRoot) { try folder.write("../밖.md", "x") }
        #expect(throws: JournalFolderError.pathOutsideRoot) { try folder.write("/tmp/밖.md", "x") }
        #expect(throws: JournalFolderError.pathOutsideRoot) { try folder.read("보관/../../밖.md") }
    }

    @Test func 한글_파일명은_NFC로_저장한다() throws {
        let root = try tempRoot()
        let folder = try JournalFolder(root: root)
        try folder.write("받은편지함.md".decomposedStringWithCanonicalMapping, "x")
        #expect(try folder.read("받은편지함.md".precomposedStringWithCanonicalMapping) == "x")
        let names = try folder.list()
        #expect(names == ["받은편지함.md"])
        #expect(names[0] == names[0].precomposedStringWithCanonicalMapping)
    }

    @Test func 하위_폴더로_옮긴다() throws {
        let folder = try JournalFolder(root: tempRoot())
        try folder.write("2026-10-01.md", "- [x] 끝\n")
        try folder.move("2026-10-01.md", to: "보관/2026/2026-10-01.md")
        #expect(try folder.read("2026-10-01.md") == nil)
        #expect(try folder.read("보관/2026/2026-10-01.md") == "- [x] 끝\n")
        #expect(try folder.list() == [])  // 최상위 파일만 나열
    }
}

@Suite("보관과 충돌 사본")
struct HousekeepingTests {
    @Test func 삼십일_지난_날짜_파일만_보관한다() {
        let names = ["2026-10-31.md", "2026-11-01.md", "2026-11-30.md", "예정.md", "받은편지함.md", "메모.md"]
        let plan = Archive.plan(fileNames: names, today: JournalDate(2026, 12, 1), keepDays: 30)
        #expect(plan == [
            .init(from: "2026-10-31.md", to: "보관/2026/2026-10-31.md"),
        ])
    }

    @Test func 충돌_사본을_알아본다() {
        #expect(ConflictCopy.isConflictCopy("받은편지함 (Hyeon's conflicted copy 2026-11-30).md"))
        #expect(ConflictCopy.isConflictCopy("예정 (현의 충돌 사본 2026-11-30).md"))
        #expect(ConflictCopy.isConflictCopy("받은편지함 (conflicted copy).md"))
        #expect(!ConflictCopy.isConflictCopy("받은편지함.md"))
    }
}

@Suite("저장소")
struct JournalRepositoryTests {
    let today = JournalDate(2026, 12, 1)

    @Test func 마지막_기록일을_찾는다() throws {
        let folder = try JournalFolder(root: tempRoot())
        try folder.write("2026-11-27.md", "- [ ] 가\n")
        try folder.write("2026-11-28.md", "- [x] 나\n")
        try folder.write("2026-12-01.md", "- [ ] 오늘\n")
        try folder.write("2026-12-02.md", "- [ ] 미래\n")
        let repo = JournalRepository(folder: folder)
        #expect(try repo.lastRecordedDay(before: today) == JournalDate(2026, 11, 28))
    }

    @Test func 아침_정리를_만들고_저장한다() throws {
        let folder = try JournalFolder(root: tempRoot())
        try folder.write("2026-11-28.md", "- [ ] 보고서 (↻1)\n")
        try folder.write("받은편지함.md", "- 우유\n")
        let repo = JournalRepository(folder: folder)

        var session = try repo.makeReviewSession(today: today)
        #expect(session.candidates.map(\.text) == ["보고서", "우유"])
        try session.decide(session.candidates[0].id, .migrate(text: "보고서"))
        try session.decide(session.candidates[1].id, .addToday)

        // 정리하는 사이 폰에서 받은편지함에 추가됨
        try folder.write("받은편지함.md", "- 우유\n- 계란\n")
        try repo.commit(try session.makeOutcome())

        #expect(try folder.read("2026-12-01.md") == "- [ ] 보고서 (↻2)\n- [ ] 우유\n")
        #expect(try folder.read("받은편지함.md") == "- 계란\n")
        #expect(try folder.read("2026-11-28.md") == "- [ ] 보고서 (↻1)\n")  // 지난 파일은 건드리지 않는다
    }

    @Test func 정리하는_사이_오늘_파일에_추가된_항목을_잃지_않는다() throws {
        let folder = try JournalFolder(root: tempRoot())
        try folder.write("받은편지함.md", "- 우유\n")
        let repo = JournalRepository(folder: folder)
        var session = try repo.makeReviewSession(today: today)
        try session.decide(session.candidates[0].id, .addToday)

        // 정리 화면이 떠 있는 동안 단축키로 할 일을 추가함
        try folder.write("2026-12-01.md", "- [ ] 단축키로 넣은 일\n")
        try repo.commit(try session.makeOutcome())
        #expect(try folder.read("2026-12-01.md") == "- [ ] 단축키로 넣은 일\n- [ ] 우유\n")
    }

    @Test func 빈_결과도_오늘_파일을_빈_채로_만든다() throws {
        // 폰이 "정리 전"이 아니라 "오늘 · 할 일 없음"으로 보이게 한다.
        let folder = try JournalFolder(root: tempRoot())
        try folder.write("2026-11-28.md", "- [ ] 버릴 일\n")
        let repo = JournalRepository(folder: folder)
        var session = try repo.makeReviewSession(today: today)
        try session.decide(session.candidates[0].id, .drop)
        try repo.commit(try session.makeOutcome())
        #expect(try folder.read("2026-12-01.md") == "")
        #expect(try repo.lastRecordedDay(before: JournalDate(2026, 12, 2)) == today)
    }

    @Test func 받은편지함_항목을_낮에_처리한다() throws {
        let folder = try JournalFolder(root: tempRoot())
        try folder.write("받은편지함.md", "- 우유\n- 빵\n- 잘못\n")
        try folder.write("2026-12-01.md", "- [ ] 기존\n")
        let repo = JournalRepository(folder: folder)
        let items = try repo.loadInbox().items
        try repo.processInbox([(items[0], .addToday), (items[1], .markDone), (items[2], .delete)], today: today)
        #expect(try folder.read("2026-12-01.md") == "- [ ] 기존\n- [ ] 우유\n- [x] 빵\n")
        #expect(try folder.read("받은편지함.md") == "")
    }

    @Test func 보관을_실행한다() throws {
        let folder = try JournalFolder(root: tempRoot())
        try folder.write("2026-10-01.md", "x")
        try folder.write("2026-11-30.md", "y")
        let repo = JournalRepository(folder: folder)
        try repo.archiveOldFiles(today: today, keepDays: 30)
        #expect(try folder.list() == ["2026-11-30.md"])
        #expect(try folder.read("보관/2026/2026-10-01.md") == "x")
    }
}
