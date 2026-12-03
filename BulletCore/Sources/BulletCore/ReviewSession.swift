import Foundation

public enum ReviewSource: Equatable, Hashable, Codable, Sendable {
    /// 마지막 기록일의 미완료 항목.
    case carried(from: JournalDate)
    /// 날짜가 된(또는 지난) 예정 항목.
    case scheduled(due: JournalDate)
    /// 폰에서 넣은 받은편지함 항목.
    case inbox

    /// 다시 타이핑해서 옮겨야 하는 항목인가.
    public var isMigration: Bool { self != .inbox }
}

public struct ReviewCandidate: Identifiable, Equatable, Hashable, Codable, Sendable {
    public let id: Int
    public let text: String
    public let carryCount: Int
    public let source: ReviewSource
    public var dueDate: JournalDate? = nil

    public var isOverMigrated: Bool { carryCount >= MigrationRules.overMigratedThreshold }
}

public enum ReviewDecision: Equatable, Hashable, Codable, Sendable {
    // 미완료·예정 항목용
    case migrate(text: String)
    case postpone(to: JournalDate)
    case split([String])
    // 받은편지함 항목용
    case addToday
    case markDone
    /// 미완료·예정에서는 "지우기", 받은편지함에서는 "삭제".
    case drop

    func isAllowed(for source: ReviewSource) -> Bool {
        switch self {
        case .drop: true
        case .migrate, .postpone, .split: source.isMigration
        case .addToday, .markDone: !source.isMigration
        }
    }
}

public enum ReviewError: Error, Equatable {
    case unknownCandidate
    case decisionNotAllowed
    case emptyText
    case dateNotInFuture
    case undecidedItems
}

public struct ReviewOutcome: Equatable, Sendable {
    public let date: JournalDate
    /// 오늘 파일에 덧붙일 항목(순서대로).
    public let addedToday: [TaskItem]
    public let removedScheduled: [ScheduledItem]
    public let addedScheduled: [ScheduledItem]
    public let processedInboxItems: [InboxItem]

    /// 세션이 본 문서에 결과를 적용한 미리보기.
    public let today: DayDocument
    public let scheduled: ScheduledDocument
}

/// 앱이 꺼져도 정리를 이어 하기 위한 진행 상황.
public struct ReviewProgress: Codable, Equatable, Sendable {
    let date: JournalDate
    let fingerprint: [ReviewCandidate]
    let decisions: [Int: ReviewDecision]
    let newItems: [TaskItem]
}

/// 아침 정리 한 번. 화면은 이 값을 보여 주고 결정을 넣기만 한다.
public struct ReviewSession: Sendable {
    public let today: JournalDate
    public let candidates: [ReviewCandidate]
    public private(set) var decisions: [Int: ReviewDecision] = [:]
    /// 정리하면서 새로 적은 일(`↻0`, 마감 날짜는 고를 수 있다).
    public private(set) var newItems: [TaskItem] = []

    private let scheduledDocument: ScheduledDocument
    private let existingToday: DayDocument?
    private let scheduledByCandidate: [Int: ScheduledItem]
    private let inboxByCandidate: [Int: InboxItem]

    public init(
        today: JournalDate,
        lastDay: (date: JournalDate, document: DayDocument)?,
        scheduled: ScheduledDocument,
        inbox: InboxDocument,
        existingToday: DayDocument?
    ) {
        var list: [ReviewCandidate] = []
        var scheduledMap: [Int: ScheduledItem] = [:]
        var inboxMap: [Int: InboxItem] = [:]

        if let lastDay {
            for task in lastDay.document.unfinishedTasks {
                list.append(ReviewCandidate(id: list.count, text: task.text, carryCount: task.carryCount, source: .carried(from: lastDay.date), dueDate: task.dueDate))
            }
        }
        for entry in scheduled.dueEntries(on: today) {
            scheduledMap[list.count] = entry.item
            list.append(ReviewCandidate(id: list.count, text: entry.item.text, carryCount: entry.item.carryCount, source: .scheduled(due: entry.item.date), dueDate: entry.item.dueDate))
        }
        for item in inbox.items {
            inboxMap[list.count] = item
            list.append(ReviewCandidate(id: list.count, text: item.text, carryCount: 0, source: .inbox, dueDate: item.dueDate))
        }

        self.today = today
        self.candidates = list
        self.scheduledDocument = scheduled
        self.existingToday = existingToday
        self.scheduledByCandidate = scheduledMap
        self.inboxByCandidate = inboxMap
    }

    // MARK: 결정

    public var undecidedCount: Int { candidates.count - decisions.count }
    public var canStartDay: Bool { undecidedCount == 0 }

    public mutating func decide(_ id: Int, _ decision: ReviewDecision) throws {
        guard let candidate = candidates.first(where: { $0.id == id }) else { throw ReviewError.unknownCandidate }
        guard decision.isAllowed(for: candidate.source) else { throw ReviewError.decisionNotAllowed }
        switch decision {
        case .migrate(let text):
            guard !text.trimmed.isEmpty else { throw ReviewError.emptyText }
        case .postpone(let date):
            guard date > today else { throw ReviewError.dateNotInFuture }
        case .split(let parts):
            guard !parts.isEmpty, parts.allSatisfy({ !$0.trimmed.isEmpty }) else { throw ReviewError.emptyText }
        case .addToday, .markDone, .drop:
            break
        }
        decisions[id] = decision
    }

    public mutating func clearDecision(_ id: Int) {
        decisions[id] = nil
    }

    public mutating func addNew(_ text: String, dueDate: JournalDate? = nil) {
        let t = text.trimmed
        guard !t.isEmpty else { return }
        newItems.append(TaskItem(text: t, dueDate: dueDate))
    }

    public mutating func removeNew(at index: Int) {
        guard newItems.indices.contains(index) else { return }
        newItems.remove(at: index)
    }

    // MARK: 진행 상황

    public var progress: ReviewProgress {
        ReviewProgress(date: today, fingerprint: candidates, decisions: decisions, newItems: newItems)
    }

    /// 같은 날, 같은 정리 대상일 때만 복원한다. 원본이 바뀌었으면 버린다.
    public mutating func restore(_ progress: ReviewProgress) {
        guard progress.date == today, progress.fingerprint == candidates else { return }
        decisions = progress.decisions
        newItems = progress.newItems
    }

    // MARK: 결과

    public func makeOutcome() throws -> ReviewOutcome {
        guard canStartDay else { throw ReviewError.undecidedItems }

        var added: [TaskItem] = []
        var removedScheduled: [ScheduledItem] = []
        var addedScheduled: [ScheduledItem] = []
        var processedInbox: [InboxItem] = []

        for candidate in candidates {
            let decision = decisions[candidate.id]!
            if let item = scheduledByCandidate[candidate.id] { removedScheduled.append(item) }
            if let item = inboxByCandidate[candidate.id] { processedInbox.append(item) }

            // 살려 두는 결정(옮기기·미루기)마다 ↻ +1. 받은편지함은 새 일이라 0부터. 마감 날짜는 따라간다.
            let due = candidate.dueDate
            switch decision {
            case .migrate(let text):
                added.append(TaskItem(text: text.trimmed, carryCount: candidate.carryCount + 1, dueDate: due))
            case .postpone(let date):
                addedScheduled.append(ScheduledItem(date: date, text: candidate.text, carryCount: candidate.carryCount + 1, dueDate: due))
            case .split(let parts):
                added += parts.map { TaskItem(text: $0.trimmed, dueDate: due) }
            case .addToday:
                added.append(TaskItem(text: candidate.text, dueDate: due))
            case .markDone:
                added.append(TaskItem(text: candidate.text, isDone: true, dueDate: due))
            case .drop:
                break
            }
        }
        added += newItems

        var todayPreview = existingToday ?? DayDocument()
        added.forEach { todayPreview.append($0) }
        var scheduledPreview = scheduledDocument
        scheduledPreview.remove(items: removedScheduled)
        addedScheduled.forEach { scheduledPreview.add($0) }

        return ReviewOutcome(
            date: today,
            addedToday: added,
            removedScheduled: removedScheduled,
            addedScheduled: addedScheduled,
            processedInboxItems: processedInbox,
            today: todayPreview,
            scheduled: scheduledPreview
        )
    }
}

// MARK: - 아침 정리 일정

/// 오늘 정리를 했는지, 비상 탈출을 썼는지 기억한다.
public struct ReviewScheduleState: Codable, Equatable, Sendable {
    public static let snoozeDuration: TimeInterval = 60 * 60

    public private(set) var lastCompleted: JournalDate?
    public private(set) var snoozeDay: JournalDate?
    public private(set) var snoozedUntil: Date?

    public init() {}

    public func needsReview(today: JournalDate, now: Date) -> Bool {
        if lastCompleted == today { return false }
        if snoozeDay == today, let until = snoozedUntil, now < until { return false }
        return true
    }

    public func canSnooze(today: JournalDate) -> Bool { snoozeDay != today }

    /// 비상 탈출이 끝나는 시각(오늘 썼을 때만).
    public func snoozeEnds(today: JournalDate) -> Date? { snoozeDay == today ? snoozedUntil : nil }

    public mutating func snooze(today: JournalDate, now: Date) {
        guard canSnooze(today: today) else { return }
        snoozeDay = today
        snoozedUntil = now.addingTimeInterval(Self.snoozeDuration)
    }

    public mutating func markCompleted(on date: JournalDate) {
        lastCompleted = date
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
