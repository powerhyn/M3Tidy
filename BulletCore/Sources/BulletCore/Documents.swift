import Foundation

// MARK: - 할 일 항목

public struct TaskItem: Equatable, Hashable, Codable, Sendable {
    public var text: String
    public var isDone: Bool
    /// 옮김 횟수 `↻N`.
    public var carryCount: Int

    public init(text: String, isDone: Bool = false, carryCount: Int = 0) {
        self.text = text
        self.isDone = isDone
        self.carryCount = carryCount
    }

    public var isOverMigrated: Bool { carryCount >= MigrationRules.overMigratedThreshold }
}

public enum MigrationRules {
    /// 이 횟수 이상 옮긴 항목은 빨간색으로 강조한다.
    public static let overMigratedThreshold = 3
}

/// `- [ ] 내용 (↻N)` 형식의 한 줄을 읽고 쓴다.
enum TaskLine {
    struct Parsed {
        var isDone: Bool
        var body: String
        var carryCount: Int
    }

    static func parse(_ line: String) -> Parsed? {
        var rest = Substring(line).drop(while: { $0 == " " || $0 == "\t" })
        guard let bullet = rest.first, "-*+".contains(bullet) else { return nil }
        rest = rest.dropFirst()
        guard rest.first == " " else { return nil }
        rest = rest.drop(while: { $0 == " " })
        guard rest.count >= 3, rest.first == "[" else { return nil }
        let mark = rest[rest.index(after: rest.startIndex)]
        let close = rest[rest.index(rest.startIndex, offsetBy: 2)]
        guard close == "]", mark == " " || mark == "x" || mark == "X" else { return nil }
        rest = rest.dropFirst(3)
        guard rest.isEmpty || rest.first == " " else { return nil }

        var body = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        var carry = 0
        if let match = body.firstMatch(of: /\s*\(↻(\d+)\)$/) {
            carry = Int(match.1) ?? 0
            body = String(body[..<match.range.lowerBound])
        }
        guard !body.isEmpty else { return nil }
        return Parsed(isDone: mark != " ", body: body, carryCount: carry)
    }

    static func format(isDone: Bool, body: String, carryCount: Int) -> String {
        "- [\(isDone ? "x" : " ")] \(body)" + (carryCount > 0 ? " (↻\(carryCount))" : "")
    }
}

/// 줄 단위로 나눈다. `\r\n`도 처리하고, 마지막 줄바꿈 뒤의 빈 조각은 버린다.
func splitLines(_ text: String) -> [String] {
    var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
    if lines.last == "" { lines.removeLast() }
    return lines
}

func joinLines(_ lines: [String]) -> String {
    lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
}

// MARK: - 날짜 파일

public struct DayDocument: Equatable, Sendable {
    public struct Entry: Identifiable, Equatable, Sendable {
        public let id: UUID
        public var item: TaskItem
        /// 읽은 그대로의 줄. 항목을 고치면 nil이 되어 표준 형식으로 다시 쓴다.
        var raw: String?
    }

    enum Line: Equatable, Sendable {
        case task(Entry)
        case other(String)
    }

    var lines: [Line]

    public init() { lines = [] }

    public init(parsing text: String) {
        lines = splitLines(text).map { line in
            if let p = TaskLine.parse(line) {
                return .task(Entry(id: UUID(), item: TaskItem(text: p.body, isDone: p.isDone, carryCount: p.carryCount), raw: line))
            }
            return .other(line)
        }
    }

    public var taskEntries: [Entry] {
        lines.compactMap { if case .task(let e) = $0 { e } else { nil } }
    }

    public var tasks: [TaskItem] { taskEntries.map(\.item) }

    public var unfinishedTasks: [TaskItem] { tasks.filter { !$0.isDone } }

    public mutating func append(_ item: TaskItem) {
        lines.append(.task(Entry(id: UUID(), item: item, raw: nil)))
    }

    public mutating func setDone(_ done: Bool, for id: UUID) {
        modify(id) { $0.isDone = done }
    }

    public mutating func setText(_ text: String, for id: UUID) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modify(id) { $0.text = trimmed }
    }

    public mutating func remove(_ id: UUID) {
        lines.removeAll { if case .task(let e) = $0 { e.id == id } else { false } }
    }

    private mutating func modify(_ id: UUID, _ change: (inout TaskItem) -> Void) {
        for i in lines.indices {
            guard case .task(var e) = lines[i], e.id == id else { continue }
            let before = e.item
            change(&e.item)
            if e.item != before { e.raw = nil }
            lines[i] = .task(e)
        }
    }

    public func serialized() -> String {
        joinLines(lines.map {
            switch $0 {
            case .other(let s): s
            case .task(let e): e.raw ?? TaskLine.format(isDone: e.item.isDone, body: e.item.text, carryCount: e.item.carryCount)
            }
        })
    }
}

// MARK: - 예정 파일

public struct ScheduledItem: Equatable, Hashable, Codable, Sendable {
    public var date: JournalDate
    public var text: String
    public var carryCount: Int

    public init(date: JournalDate, text: String, carryCount: Int = 0) {
        self.date = date
        self.text = text
        self.carryCount = carryCount
    }
}

public struct ScheduledDocument: Equatable, Sendable {
    public struct Entry: Identifiable, Equatable, Sendable {
        public let id: UUID
        public var item: ScheduledItem
        var raw: String?
    }

    enum Line: Equatable, Sendable {
        case item(Entry)
        case other(String)
    }

    var lines: [Line]

    public init() { lines = [] }

    public init(parsing text: String) {
        lines = splitLines(text).map { line in
            guard let p = TaskLine.parse(line), !p.isDone,
                  let bar = p.body.firstIndex(of: "|"),
                  let date = JournalDate(string: p.body[..<bar].trimmingCharacters(in: .whitespaces))
            else { return .other(line) }
            let text = p.body[p.body.index(after: bar)...].trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return .other(line) }
            return .item(Entry(id: UUID(), item: ScheduledItem(date: date, text: text, carryCount: p.carryCount), raw: line))
        }
    }

    public var entries: [Entry] {
        lines.compactMap { if case .item(let e) = $0 { e } else { nil } }
    }

    public var items: [ScheduledItem] { entries.map(\.item) }

    /// 날짜가 오늘이거나 이미 지난 항목.
    public func dueEntries(on today: JournalDate) -> [Entry] {
        entries.filter { $0.item.date <= today }
    }

    /// 날짜순 위치에 넣는다(같은 날짜면 뒤에).
    public mutating func add(_ item: ScheduledItem) {
        let entry = Line.item(Entry(id: UUID(), item: item, raw: nil))
        if let i = lines.firstIndex(where: { if case .item(let e) = $0 { e.item.date > item.date } else { false } }) {
            lines.insert(entry, at: i)
        } else {
            lines.append(entry)
        }
    }

    public mutating func remove(ids: Set<UUID>) {
        lines.removeAll { if case .item(let e) = $0 { ids.contains(e.id) } else { false } }
    }

    /// 같은 내용의 항목을 하나씩 지운다(다른 곳에서 다시 읽은 문서에 적용할 때 쓴다).
    public mutating func remove(items: [ScheduledItem]) {
        var pending = items
        lines.removeAll { line in
            guard case .item(let e) = line, let i = pending.firstIndex(of: e.item) else { return false }
            pending.remove(at: i)
            return true
        }
    }

    public func serialized() -> String {
        joinLines(lines.map {
            switch $0 {
            case .other(let s): s
            case .item(let e): e.raw ?? TaskLine.format(isDone: false, body: "\(e.item.date) | \(e.item.text)", carryCount: e.item.carryCount)
            }
        })
    }
}

// MARK: - 받은편지함

public struct InboxItem: Equatable, Hashable, Codable, Sendable {
    public var text: String
    /// 앞뒤 공백을 뺀 원래 줄. 처리한 뒤 이 줄을 지운다.
    public var rawLine: String

    public init(text: String, rawLine: String) {
        self.text = text
        self.rawLine = rawLine
    }
}

public struct InboxDocument: Equatable, Sendable {
    public var items: [InboxItem]

    public init() { items = [] }

    public init(parsing text: String) {
        items = splitLines(text).compactMap(Self.item(from:))
    }

    static func item(from line: String) -> InboxItem? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return nil }
        var text = trimmed
        if let p = TaskLine.parse(trimmed) {
            text = p.body
        } else if let first = trimmed.first, "-*+".contains(first), trimmed.dropFirst().first == " " {
            text = trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces)
        }
        guard !text.isEmpty else { return nil }
        return InboxItem(text: text, rawLine: trimmed)
    }

    /// `current`에서 처리한 항목의 줄만 하나씩 지운다. 그 사이 새로 들어온 줄은 남긴다.
    public static func removing(_ processed: [InboxItem], from current: String) -> String {
        var pending = processed.map(\.rawLine)
        var kept: [String] = []
        for line in splitLines(current) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if let i = pending.firstIndex(of: trimmed) {
                pending.remove(at: i)
            } else {
                kept.append(line.hasSuffix("\r") ? String(line.dropLast()) : line)
            }
        }
        while let last = kept.last, last.trimmingCharacters(in: .whitespaces).isEmpty { kept.removeLast() }
        return joinLines(kept)
    }
}
