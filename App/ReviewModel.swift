import Foundation
import BulletCore
import Observation

/// 아침 정리 화면 하나의 상태.
@MainActor
@Observable
final class ReviewModel {
    enum Mode: Equatable {
        case overview
        case migrate(Int)
        case postpone(Int)
        case split(Int)
    }

    private(set) var session: ReviewSession
    let existingToday: [TaskItem]
    let threshold: Double
    let offline: Bool
    let canSnooze: Bool

    var mode: Mode = .overview
    private(set) var typed: [Int: String] = [:]
    /// 베껴 쓰기를 한 번 통과한 항목. 통과한 뒤에는 자유롭게 다듬을 수 있다.
    private(set) var passed: Set<Int> = []
    var errorMessage: String?

    @ObservationIgnored var onChange: ((ReviewSession) -> Void)?
    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored var onSnooze: (() -> Void)?

    init(session: ReviewSession, existingToday: [TaskItem], threshold: Double, offline: Bool, canSnooze: Bool) {
        self.session = session
        self.existingToday = existingToday
        self.threshold = threshold
        self.offline = offline
        self.canSnooze = canSnooze
        // 복원된 "옮기기" 결정은 이미 통과한 것으로 본다.
        for (id, decision) in session.decisions {
            if case .migrate(let text) = decision {
                typed[id] = text
                passed.insert(id)
            }
        }
    }

    var candidates: [ReviewCandidate] { session.candidates }
    var today: JournalDate { session.today }

    func candidate(_ id: Int) -> ReviewCandidate? { candidates.first { $0.id == id } }
    func decision(_ id: Int) -> ReviewDecision? { session.decisions[id] }

    // MARK: 베껴 쓰기

    func typedText(_ id: Int) -> String { typed[id] ?? "" }

    func setTyped(_ id: Int, _ text: String) {
        typed[id] = text
        guard let c = candidate(id) else { return }
        if Similarity.passes(original: c.text, typed: text, threshold: threshold) { passed.insert(id) }
    }

    func ratio(_ id: Int) -> Double {
        guard let c = candidate(id) else { return 0 }
        return Similarity.ratio(c.text, typedText(id))
    }

    func canMigrate(_ id: Int) -> Bool {
        passed.contains(id) && !typedText(id).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func migrate(_ id: Int) {
        guard canMigrate(id) else { return }
        decide(id, .migrate(text: typedText(id)))
    }

    // MARK: 결정

    func decide(_ id: Int, _ decision: ReviewDecision) {
        do {
            try session.decide(id, decision)
            errorMessage = nil
            mode = .overview
            onChange?(session)
        } catch ReviewError.emptyText {
            errorMessage = L("내용을 입력해 주세요.")
        } catch ReviewError.dateNotInFuture {
            errorMessage = L("내일 이후 날짜를 골라 주세요.")
        } catch {
            errorMessage = L("처리하지 못했어요.")
        }
    }

    func undo(_ id: Int) {
        session.clearDecision(id)
        onChange?(session)
    }

    func addNew(_ text: String, dueDate: JournalDate? = nil) {
        session.addNew(text, dueDate: dueDate)
        onChange?(session)
    }

    func removeNew(at index: Int) {
        session.removeNew(at: index)
        onChange?(session)
    }

    /// 오른쪽 "오늘" 미리보기에 보여 줄 항목.
    var plannedToday: [(text: String, isDone: Bool, carry: Int, due: JournalDate?)] {
        var list: [(String, Bool, Int, JournalDate?)] = []
        for c in candidates {
            switch session.decisions[c.id] {
            case .migrate(let text): list.append((text, false, c.carryCount + 1, c.dueDate))
            case .split(let parts): list += parts.map { ($0, false, 0, c.dueDate) }
            case .addToday: list.append((c.text, false, 0, c.dueDate))
            case .markDone: list.append((c.text, true, 0, c.dueDate))
            default: break
            }
        }
        return list
    }

    func start() {
        guard session.canStartDay else { return }
        onFinish?()
    }

    func snooze() {
        guard canSnooze else { return }
        onSnooze?()
    }
}
