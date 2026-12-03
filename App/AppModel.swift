import AppKit
import BulletCore
import Observation

/// 앱 전체 상태. 파일이 원본이고, 이 모델은 읽어 온 사본을 보여 줄 뿐이다.
@MainActor
@Observable
final class AppModel {
    @ObservationIgnored let prefs: Preferences
    private(set) var repository: JournalRepository

    /// 디버그용: 기록일을 며칠 앞당긴다(재실행하면 0).
    private(set) var debugDayOffset = 0

    private(set) var schedule: ReviewScheduleState
    /// 플로팅 창이 보여 주는 날. 오늘 정리를 마쳤으면 오늘, 아니면 마지막으로 정리한 날.
    private(set) var displayDate: JournalDate
    private(set) var displayDocument = DayDocument()
    /// 정리 전에 오늘 파일에 미리 들어간 항목(단축키·받은편지함 처리).
    private(set) var todayDocument = DayDocument()
    private(set) var inbox = InboxDocument()
    private(set) var conflictCopies: [String] = []
    private(set) var review: ReviewModel?
    /// Dropbox 동기화(연결 안 했으면 아무것도 안 함).
    var sync: SyncCoordinator?
    var errorMessage: String?

    /// 하루 시작 시각이 바뀌었다(설정 파일이 바뀜). 하루 경계 타이머를 다시 잡는다.
    @ObservationIgnored var onDayStartChanged: (() -> Void)?
    @ObservationIgnored var onPresentReview: ((ReviewModel) -> Void)?
    @ObservationIgnored var onDismissReview: (() -> Void)?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var snoozeTimer: Timer?
    @ObservationIgnored private var isPreparingReview = false
    @ObservationIgnored private var notifiedConflicts: Set<String> = []

    /// `folderURL`·`schedule`은 스냅샷처럼 실제 데이터를 쓰지 않을 때만 넘긴다.
    init(prefs: Preferences, folderURL: URL? = nil, schedule: ReviewScheduleState? = nil) {
        self.prefs = prefs
        // Application Support 아래 폴더는 항상 만들 수 있다.
        self.repository = JournalRepository(folder: try! JournalFolder(root: folderURL ?? prefs.journalFolderURL))
        self.schedule = schedule ?? prefs.scheduleState
        self.dayStartHour = prefs.dayStartHour
        self.displayDate = JournalClock(startHour: prefs.dayStartHour).journalDate(for: Date())
    }

    /// 하루 시작(리셋) 시각. 할 일 폴더의 `설정.md`가 원본이라 폰과 함께 쓴다. 파일을 읽기 전엔 마지막 값.
    private(set) var dayStartHour: Int

    var clock: JournalClock { JournalClock(startHour: dayStartHour) }
    var today: JournalDate { clock.journalDate(for: Date()).adding(days: debugDayOffset) }
    var folderURL: URL { repository.folder.root }

    var isReviewPending: Bool { schedule.lastCompleted != today }
    var snoozeEnds: Date? { schedule.snoozeEnds(today: today) }
    var hasIssue: Bool { !conflictCopies.isEmpty || errorMessage != nil || (sync?.hasIssue ?? false) }

    var remainingCount: Int { openEntries.count }

    /// 플로팅 창에 보이는 미완료 항목(보는 날 + 정리 전에 오늘 파일에 미리 적은 일).
    /// 마감 없는 일(ASAP)이 먼저 적은 순서대로, 그다음 마감이 가까운 순서.
    var openEntries: [(entry: DayDocument.Entry, date: JournalDate)] {
        var list = displayDocument.taskEntries.filter { !$0.item.isDone }.map { (entry: $0, date: displayDate) }
        if displayDate != today {
            list += todayDocument.taskEntries.filter { !$0.item.isDone }.map { (entry: $0, date: today) }
        }
        return TaskOrdering.sorted(list) { $0.entry.item.dueDate }
    }

    // MARK: 시작

    func start() {
        reload()
        watcher = FolderWatcher(url: folderURL) { [weak self] in self?.reload() }
        checkReview()
    }

    func reload() {
        do {
            applySharedSettings(try repository.loadSharedSettings())
            let t = today
            let shown = schedule.lastCompleted.map { min($0, t) } ?? t
            if shown != displayDate { displayDate = shown; displayDocument = DayDocument() }
            assign(&displayDocument, try repository.loadDay(shown) ?? DayDocument())
            assign(&todayDocument, shown == t ? DayDocument() : (try repository.loadDay(t) ?? DayDocument()))
            let newInbox = try repository.loadInbox()
            if newInbox != inbox { inbox = newInbox }
            let copies = try repository.conflictCopies()
            if copies != conflictCopies { conflictCopies = copies }
            notifyNewConflicts()
            if errorMessage != nil { errorMessage = nil }
        } catch {
            errorMessage = L("파일을 읽지 못했어요: %@", error.localizedDescription)
        }
    }

    private func applySharedSettings(_ settings: SharedSettings) {
        guard settings.dayStartHour != dayStartHour else { return }
        dayStartHour = settings.dayStartHour
        prefs.dayStartHour = settings.dayStartHour
        onDayStartChanged?()
    }

    /// 설정 창에서 하루 시작 시각을 바꿨다. 파일에 적으면 Dropbox로 폰에도 간다.
    /// 그 때문에 날짜가 넘어가도 바로 정리 화면을 띄우지 않고, 다음 잠금 해제 때 정리한다.
    func setDayStartHour(_ hour: Int) {
        perform { try repository.updateSharedSettings { $0.dayStartHour = hour } }
        dayBoundaryPassed()
    }

    /// 내용이 같으면 바꾸지 않는다(화면의 편집 상태가 매번 초기화되지 않게).
    private func assign(_ target: inout DayDocument, _ value: DayDocument) {
        if target.serialized() != value.serialized() || target.tasks.count != value.tasks.count { target = value }
    }

    private func notifyNewConflicts() {
        let fresh = Set(conflictCopies).subtracting(notifiedConflicts)
        guard !fresh.isEmpty else { return }
        notifiedConflicts.formUnion(fresh)
        Notifier.post(id: "conflict", title: L("충돌 사본이 생겼어요"), body: fresh.sorted().joined(separator: ", "))
    }

    // MARK: 아침 정리

    func checkReview() {
        guard review == nil, !isPreparingReview else { return }
        let t = today
        guard schedule.needsReview(today: t, now: Date()) else {
            scheduleSnoozeTimer()
            return
        }
        isPreparingReview = true
        Task { [weak self] in
            guard let self else { return }
            let offline = await self.syncBeforeReview()
            self.isPreparingReview = false
            self.presentReview(today: t, offline: offline)
        }
    }

    /// Dropbox와 최대 10초 맞춘다. 연결돼 있는데 맞추지 못했으면 true(오프라인 표시).
    private func syncBeforeReview() async -> Bool {
        let offline = await sync?.syncBeforeReview() ?? false
        reload()
        return offline
    }

    private func presentReview(today t: JournalDate, offline: Bool) {
        guard review == nil else { return }
        do {
            reload()
            var session = try repository.makeReviewSession(today: t)
            if let progress = prefs.reviewProgress { session.restore(progress) }
            let model = ReviewModel(
                session: session,
                existingToday: try repository.loadDay(t)?.tasks ?? [],
                threshold: prefs.similarityThreshold,
                offline: offline,
                canSnooze: schedule.canSnooze(today: t)
            )
            model.onChange = { [weak self] session in self?.prefs.reviewProgress = session.progress }
            model.onFinish = { [weak self, weak model] in
                guard let self, let model else { return }
                self.finishReview(model)
            }
            model.onSnooze = { [weak self] in self?.snoozeReview() }
            review = model
            onPresentReview?(model)
        } catch {
            errorMessage = L("아침 정리를 준비하지 못했어요: %@", error.localizedDescription)
        }
    }

    private func finishReview(_ model: ReviewModel) {
        do {
            let outcome = try model.session.makeOutcome()
            try repository.commit(outcome)
            schedule.markCompleted(on: outcome.date)
            prefs.scheduleState = schedule
            prefs.reviewProgress = nil
            try? repository.archiveOldFiles(today: outcome.date)
        } catch {
            model.errorMessage = L("저장하지 못했어요: %@", error.localizedDescription)
            return
        }
        review = nil
        onDismissReview?()
        reload()
    }

    private func snoozeReview() {
        schedule.snooze(today: today, now: Date())
        prefs.scheduleState = schedule
        review = nil
        onDismissReview?()
        scheduleSnoozeTimer()
        reload()
    }

    private func scheduleSnoozeTimer() {
        snoozeTimer?.invalidate()
        guard let end = snoozeEnds, end > Date(), schedule.lastCompleted != today else { return }
        let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkReview() }
        }
        RunLoop.main.add(timer, forMode: .common)
        snoozeTimer = timer
    }

    /// 맥을 쓰는 중에 06:00이 지났다. 알림만 보내고 다음 잠금 해제 때 정리한다.
    func dayBoundaryPassed() {
        reload()
        guard review == nil, schedule.needsReview(today: today, now: Date()) else { return }
        Notifier.post(id: "new-day", title: L("새 날이 시작됐어요"), body: L("다음 잠금 해제 때 아침 정리를 해요."))
    }

    /// 메뉴에서 "지금 아침 정리"를 눌렀을 때(비상 탈출 중에도 바로 시작).
    func startReviewNow() {
        guard review == nil, isReviewPending else { return }
        isPreparingReview = true
        let t = today
        Task { [weak self] in
            guard let self else { return }
            let offline = await self.syncBeforeReview()
            self.isPreparingReview = false
            self.presentReview(today: t, offline: offline)
        }
    }

    func debugAdvanceDay() {
        debugDayOffset += 1
        reload()
        checkReview()
    }

    // MARK: 낮 동안의 편집

    func addTask(_ text: String, dueDate: JournalDate? = nil) {
        perform { try repository.addTask(text, dueDate: dueDate, today: today) }
    }

    func setDueDate(_ entry: DayDocument.Entry, to dueDate: JournalDate?, on date: JournalDate) {
        mutate(entry, on: date) { doc, id in doc.setDueDate(dueDate, for: id) }
    }

    func toggleDone(_ entry: DayDocument.Entry, on date: JournalDate) {
        mutate(entry, on: date) { doc, id in doc.setDone(!entry.item.isDone, for: id) }
    }

    func editText(_ entry: DayDocument.Entry, to text: String, on date: JournalDate) {
        mutate(entry, on: date) { doc, id in doc.setText(text, for: id) }
    }

    func delete(_ entry: DayDocument.Entry, on date: JournalDate) {
        mutate(entry, on: date) { doc, id in doc.remove(id) }
    }

    func processInbox(_ item: InboxItem, _ action: InboxAction) {
        perform { try repository.processInbox([(item, action)], today: today) }
    }

    /// 화면에 보이는 항목의 위치로 파일 속 같은 항목을 찾아 고친다.
    /// 그 사이 파일이 바뀌어 내용이 다르면 아무것도 하지 않고 다시 읽는다.
    private func mutate(_ entry: DayDocument.Entry, on date: JournalDate, _ change: @escaping (inout DayDocument, UUID) -> Void) {
        let shown = date == displayDate ? displayDocument : todayDocument
        guard let index = shown.taskEntries.firstIndex(where: { $0.id == entry.id }) else { return }
        perform {
            try repository.updateDay(date) { doc in
                let entries = doc.taskEntries
                guard entries.indices.contains(index), entries[index].item == entry.item else { return }
                change(&doc, entries[index].id)
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            errorMessage = L("저장하지 못했어요: %@", error.localizedDescription)
        }
        reload()
    }
}
