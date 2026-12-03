import Foundation

public enum JournalFolderError: Error, Equatable {
    case pathOutsideRoot
}

/// 할 일 폴더 하나만 다룬다. 이 폴더 밖의 경로는 읽지도 쓰지도 않는다.
public struct JournalFolder: Sendable {
    public let root: URL

    public init(root: URL) throws {
        self.root = root.standardizedFileURL
        try FileManager.default.createDirectory(at: self.root, withIntermediateDirectories: true)
    }

    /// 상대 경로를 검사해 폴더 안의 URL로 바꾼다. 파일명은 NFC로 맞춘다.
    func url(for relativePath: String) throws -> URL {
        let path = relativePath.precomposedStringWithCanonicalMapping
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.hasPrefix("/"), !path.hasPrefix("~"), !parts.isEmpty,
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." })
        else { throw JournalFolderError.pathOutsideRoot }
        let url = root.appendingPathComponent(path).standardizedFileURL
        guard url.path.hasPrefix(root.path + "/") else { throw JournalFolderError.pathOutsideRoot }
        return url
    }

    public func read(_ relativePath: String) throws -> String? {
        let url = try url(for: relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// 임시 파일에 쓴 뒤 교체한다(원자적 쓰기).
    public func write(_ relativePath: String, _ content: String) throws {
        let url = try url(for: relativePath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(content.utf8).write(to: url, options: .atomic)
    }

    public func move(_ from: String, to destination: String) throws {
        let source = try url(for: from)
        let target = try url(for: destination)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: source, to: target)
    }

    /// 파일을 지운다. 없으면 아무것도 안 한다.
    public func remove(_ relativePath: String) throws {
        let url = try url(for: relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    /// 하위 폴더까지 모든 일반 파일의 상대 경로(NFC, 정렬). 숨김 파일·폴더는 뺀다.
    public func listAll() throws -> [String] {
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        var paths: [String] = []
        let prefix = root.path + "/"
        for case let url as URL in enumerator {
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let full = url.standardizedFileURL.path
            guard full.hasPrefix(prefix) else { continue }
            paths.append(String(full.dropFirst(prefix.count)).precomposedStringWithCanonicalMapping)
        }
        return paths.sorted()
    }

    /// 최상위의 일반 파일 이름(NFC, 정렬).
    public func list() throws -> [String] {
        let urls = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
        return try urls
            .filter { try $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true }
            .map { $0.lastPathComponent.precomposedStringWithCanonicalMapping }
            .sorted()
    }
}

// MARK: - 보관과 충돌 사본

public enum Archive {
    public static let folderName = "보관"

    public struct Move: Equatable, Sendable {
        public let from: String
        public let to: String
    }

    /// `keepDays`일보다 오래된 날짜 파일을 `보관/YYYY/`로 옮기는 계획.
    public static func plan(fileNames: [String], today: JournalDate, keepDays: Int) -> [Move] {
        let cutoff = today.adding(days: -keepDays)
        return fileNames.compactMap { name in
            guard let date = JournalRepository.date(fromFileName: name), date < cutoff else { return nil }
            return Move(from: name, to: "\(folderName)/\(String(format: "%04d", date.year))/\(name)")
        }
    }
}

public enum ConflictCopy {
    public static func isConflictCopy(_ fileName: String) -> Bool {
        let name = fileName.precomposedStringWithCanonicalMapping.lowercased()
        return name.contains("conflicted copy") || name.contains("충돌 사본") || name.contains("충돌된 사본")
    }
}

// MARK: - 저장소

public enum InboxAction: Equatable, Sendable {
    case addToday
    case markDone
    case delete
}

/// 할 일 폴더의 파일들을 문서 단위로 읽고 쓴다.
/// 쓰기 직전에는 항상 파일을 다시 읽어, 그 사이 다른 곳에서 바뀐 내용을 잃지 않는다.
public struct JournalRepository: Sendable {
    public static let inboxFileName = "받은편지함.md"
    public static let scheduledFileName = "예정.md"

    public let folder: JournalFolder

    public init(folder: JournalFolder) {
        self.folder = folder
    }

    public static func fileName(for date: JournalDate) -> String { "\(date).md" }

    public static func date(fromFileName name: String) -> JournalDate? {
        guard name.hasSuffix(".md") else { return nil }
        return JournalDate(string: String(name.dropLast(3)))
    }

    // MARK: 읽기

    public func loadDay(_ date: JournalDate) throws -> DayDocument? {
        try folder.read(Self.fileName(for: date)).map(DayDocument.init(parsing:))
    }

    public func loadScheduled() throws -> ScheduledDocument {
        try folder.read(Self.scheduledFileName).map(ScheduledDocument.init(parsing:)) ?? ScheduledDocument()
    }

    public func loadInbox() throws -> InboxDocument {
        try folder.read(Self.inboxFileName).map(InboxDocument.init(parsing:)) ?? InboxDocument()
    }

    /// `date`보다 앞선 가장 최근 날짜 파일.
    public func lastRecordedDay(before date: JournalDate) throws -> JournalDate? {
        try folder.list().compactMap(Self.date(fromFileName:)).filter { $0 < date }.max()
    }

    public func conflictCopies() throws -> [String] {
        try folder.list().filter(ConflictCopy.isConflictCopy)
    }

    // MARK: 아침 정리

    public func makeReviewSession(today: JournalDate) throws -> ReviewSession {
        let last = try lastRecordedDay(before: today).flatMap { date in
            try loadDay(date).map { (date: date, document: $0) }
        }
        return ReviewSession(
            today: today,
            lastDay: last,
            scheduled: try loadScheduled(),
            inbox: try loadInbox(),
            existingToday: try loadDay(today)
        )
    }

    public func commit(_ outcome: ReviewOutcome) throws {
        try appendToDay(outcome.date, outcome.addedToday)
        // 넣은 일이 없어도 오늘 파일은 만든다. 폰이 "정리 전"이 아니라 "오늘"로 알아보게 하려는 것.
        let todayFile = Self.fileName(for: outcome.date)
        if try folder.read(todayFile) == nil {
            try folder.write(todayFile, "")
        }

        if !outcome.removedScheduled.isEmpty || !outcome.addedScheduled.isEmpty {
            var scheduled = try loadScheduled()
            scheduled.remove(items: outcome.removedScheduled)
            outcome.addedScheduled.forEach { scheduled.add($0) }
            try folder.write(Self.scheduledFileName, scheduled.serialized())
        }

        try removeFromInbox(outcome.processedInboxItems)
    }

    // MARK: 낮 동안

    /// 받은편지함 항목을 플로팅 창에서 바로 처리한다.
    public func processInbox(_ actions: [(InboxItem, InboxAction)], today: JournalDate) throws {
        let added: [TaskItem] = actions.compactMap { item, action in
            switch action {
            case .addToday: TaskItem(text: item.text, dueDate: item.dueDate)
            case .markDone: TaskItem(text: item.text, isDone: true, dueDate: item.dueDate)
            case .delete: nil
            }
        }
        try appendToDay(today, added)
        try removeFromInbox(actions.map(\.0))
    }

    public func addTask(_ text: String, dueDate: JournalDate? = nil, today: JournalDate) throws {
        let t = text.trimmed
        guard !t.isEmpty else { return }
        try appendToDay(today, [TaskItem(text: t, dueDate: dueDate)])
    }

    // MARK: 함께 쓰는 설정

    public func loadSharedSettings() throws -> SharedSettings {
        SharedSettings(parsing: try folder.read(SharedSettings.fileName) ?? "")
    }

    /// 설정 파일을 다시 읽고 고친 뒤 저장한다(모르는 줄은 그대로 둔다).
    public func updateSharedSettings(_ change: (inout SharedSettings) -> Void) throws {
        let current = try folder.read(SharedSettings.fileName)
        var settings = SharedSettings(parsing: current ?? "")
        let before = settings
        change(&settings)
        guard settings != before || current == nil else { return }
        try folder.write(SharedSettings.fileName, settings.serialized(updating: current))
    }

    /// 오늘 파일을 다시 읽고 고친 뒤 저장한다.
    public func updateDay(_ date: JournalDate, _ change: (inout DayDocument) -> Void) throws {
        var doc = try loadDay(date) ?? DayDocument()
        let before = doc
        change(&doc)
        guard doc != before else { return }
        try folder.write(Self.fileName(for: date), doc.serialized())
    }

    public func archiveOldFiles(today: JournalDate, keepDays: Int = 30) throws {
        for move in Archive.plan(fileNames: try folder.list(), today: today, keepDays: keepDays) {
            try folder.move(move.from, to: move.to)
        }
    }

    // MARK: 내부

    private func appendToDay(_ date: JournalDate, _ items: [TaskItem]) throws {
        guard !items.isEmpty else { return }
        try updateDay(date) { doc in items.forEach { doc.append($0) } }
    }

    private func removeFromInbox(_ items: [InboxItem]) throws {
        guard !items.isEmpty, let current = try folder.read(Self.inboxFileName) else { return }
        try folder.write(Self.inboxFileName, InboxDocument.removing(items, from: current))
    }
}
