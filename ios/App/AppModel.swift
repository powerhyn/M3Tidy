import AuthenticationServices
import BulletCore
import Foundation
import Observation
import SwiftUI

/// 앱 전체 상태. Dropbox의 할 일 폴더를 폰에 통째로 맞춰 두고(SyncEngine), 그 사본을 읽고 쓴다.
/// 오프라인에서 고친 것도 사본에 남아 있다가 다음 동기화 때 줄 단위로 합쳐진다.
@MainActor
@Observable
final class AppModel {
    enum SyncStatus: Equatable {
        case disconnected
        case connecting
        case syncing
        case idle
        case offline
        case authExpired
        case error(String)
    }

    // MARK: 상태

    var language: AppLanguage {
        didSet {
            Loc.current = language
            UserDefaults.standard.set(language.rawValue, forKey: "language")
        }
    }

    private(set) var status: SyncStatus = .disconnected
    private(set) var lastSync: Date?
    /// 아직 Dropbox에 올리지 못한 로컬 변경이 있다.
    private(set) var hasUnsentChanges = false
    private(set) var loadedOnce = false

    /// 보여 주는 날. 오늘 파일이 있으면 오늘, 없으면(맥에서 정리 전) 오늘 이전 가장 최근 날.
    private(set) var displayDate: JournalDate?
    private(set) var today: JournalDate
    private(set) var document = DayDocument()
    private(set) var inbox = InboxDocument()
    private(set) var dayStartHour = SharedSettings.defaultDayStartHour
    var errorMessage: String?

    @ObservationIgnored let repository: JournalRepository
    @ObservationIgnored private let stateURL: URL
    @ObservationIgnored private var tokens: DropboxTokens?
    // 연결 여부(isConnected)가 화면에 반영되도록 관찰한다.
    private var engine: SyncEngine?
    @ObservationIgnored private var running: Task<Bool, Never>?
    @ObservationIgnored private var rerunRequested = false
    @ObservationIgnored private var ticker: Task<Void, Never>?

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("M3BulletJournal", isDirectory: true)
        // Application Support 아래 폴더는 항상 만들 수 있다.
        repository = JournalRepository(folder: try! JournalFolder(root: support.appendingPathComponent(DropboxConfig.rootFolder, isDirectory: true)))
        stateURL = support.appendingPathComponent("sync-state.json")
        let saved = UserDefaults.standard.string(forKey: "language").flatMap(AppLanguage.init(rawValue:)) ?? .korean
        language = saved
        Loc.current = saved
        today = JournalClock().journalDate(for: Date())
        if let refresh = TokenStore.load() { setUp(refreshToken: refresh) }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") { seedDemo() }
        #endif
        reload()
    }

    /// 디버그용: Dropbox 없이 화면을 보는 예시 모드(`-demo`로 실행).
    private var demo = false

    var isConnected: Bool { engine != nil || demo }
    var isToday: Bool { displayDate != nil && displayDate == today }
    var hasProblem: Bool {
        switch status {
        case .offline, .authExpired, .error: true
        default: false
        }
    }

    /// 미완료: 마감 없는 일(ASAP)이 먼저 적은 순서, 그다음 마감이 가까운 순.
    var openEntries: [DayDocument.Entry] {
        TaskOrdering.sorted(document.taskEntries.filter { !$0.item.isDone }, due: \.item.dueDate)
    }

    /// 완료: 파일 순서 그대로.
    var doneEntries: [DayDocument.Entry] { document.taskEntries.filter(\.item.isDone) }

    var inboxItems: [InboxItem] { TaskOrdering.sorted(inbox.items, due: \.dueDate) }

    var problemText: String? {
        switch status {
        case .offline: L("오프라인이에요. 연결되면 보낼게요.")
        case .authExpired: L("Dropbox 연결이 끊겼어요. 다시 연결해 주세요.")
        case .error(let message): L("동기화 문제: %@", message)
        default: errorMessage
        }
    }

    // MARK: 읽기

    func reload() {
        do {
            let settings = try repository.loadSharedSettings()
            dayStartHour = settings.dayStartHour
            let t = JournalClock(startHour: settings.dayStartHour).journalDate(for: Date())
            if t != today { today = t }
            let date = try repository.folder.list().compactMap(JournalRepository.date(fromFileName:)).filter { $0 <= t }.max()
            if date != displayDate { displayDate = date }
            let doc = try date.flatMap { try repository.loadDay($0) } ?? DayDocument()
            if doc.serialized() != document.serialized() || doc.tasks.count != document.tasks.count { document = doc }
            let newInbox = try repository.loadInbox()
            if newInbox != inbox { inbox = newInbox }
        } catch {
            errorMessage = L("파일을 저장하지 못했어요: %@", error.localizedDescription)
        }
    }

    // MARK: 고치기 (사본에 먼저 쓰고 동기화한다)

    func toggle(_ entry: DayDocument.Entry) {
        guard let date = displayDate,
              let index = document.taskEntries.firstIndex(where: { $0.id == entry.id }) else { return }
        perform {
            try repository.updateDay(date) { doc in
                let entries = doc.taskEntries
                // 그 사이 파일이 바뀌어 같은 자리의 항목이 다르면 건드리지 않는다.
                guard entries.indices.contains(index), entries[index].item == entry.item else { return }
                doc.setDone(!entry.item.isDone, for: entries[index].id)
            }
        }
    }

    /// 받은편지함 끝에 `- 내용 📅 YYYY-MM-DD` 줄을 덧붙인다. 처리는 맥의 아침 정리에서.
    func add(_ text: String, dueDate: JournalDate?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        perform {
            let name = JournalRepository.inboxFileName
            var lines = (try repository.folder.read(name) ?? "")
                .replacingOccurrences(of: "\r\n", with: "\n")
                .components(separatedBy: "\n")
            while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
            lines.append("- " + DueMark.append(dueDate, to: trimmed))
            try repository.folder.write(name, lines.joined(separator: "\n") + "\n")
        }
    }

    /// 하루 시작 시각은 `설정.md`로 맥·안드로이드와 함께 쓴다. 최신 파일에 고쳐 쓴다.
    func setDayStartHour(_ hour: Int) {
        Task {
            if isConnected { await syncNow() }
            perform { try repository.updateSharedSettings { $0.dayStartHour = hour } }
        }
    }

    private func perform(_ change: () throws -> Void) {
        do {
            try change()
            errorMessage = nil
            hasUnsentChanges = isConnected
        } catch {
            errorMessage = L("파일을 저장하지 못했어요: %@", error.localizedDescription)
        }
        reload()
        Task { await syncNow() }
    }

    // MARK: 연결

    func connect(using session: WebAuthenticationSession) async {
        guard status != .connecting else { return }
        status = .connecting
        do {
            let refresh = try await DropboxAuth.authorize(using: session)
            TokenStore.save(refresh)
            setUp(refreshToken: refresh)
            await syncNow()
        } catch DropboxAuthError.cancelled {
            status = engine == nil ? .disconnected : .idle
        } catch {
            status = engine == nil ? .disconnected : .idle
            errorMessage = L("Dropbox에 연결하지 못했어요") + ": " + ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    /// 이 폰에서만 끊는다. 폰의 사본도 지운다(다시 연결하면 새로 받는다).
    func disconnect() {
        let tokens = self.tokens
        Task { if let token = await tokens?.current() { await DropboxAuth.revoke(accessToken: token) } }
        TokenStore.delete()
        if let engine { Task { await engine.resetState() } }
        try? FileManager.default.removeItem(at: stateURL)
        let root = repository.folder.root
        for url in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: url)
        }
        engine = nil
        self.tokens = nil
        ticker?.cancel()
        status = .disconnected
        lastSync = nil
        hasUnsentChanges = false
        loadedOnce = false
        errorMessage = nil
        reload()
    }

    private func setUp(refreshToken: String) {
        let tokens = DropboxTokens(refreshToken: refreshToken)
        let client = DropboxClient(rootFolder: DropboxConfig.rootFolder) { force in try await tokens.token(force: force) }
        self.tokens = tokens
        engine = SyncEngine(folder: repository.folder, remote: client, stateURL: stateURL)
        status = .idle
    }

    // MARK: 동기화

    /// 앱이 앞에 있는 동안: 바로 한 번, 그 뒤 1분마다.
    func becameActive() {
        reload()
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                await self?.syncNow()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    func becameInactive() {
        ticker?.cancel()
        ticker = nil
    }

    /// 한 번 돌린다. 이미 도는 중이면 그 결과를 기다리고, 끝난 뒤 한 번 더 돈다.
    @discardableResult
    func syncNow() async -> Bool {
        guard let engine else { return false }
        if let running {
            rerunRequested = true
            return await running.value
        }
        let task = Task<Bool, Never> { [weak self] in
            guard let self else { return false }
            return await self.runOnce(engine)
        }
        running = task
        let ok = await task.value
        running = nil
        if rerunRequested {
            rerunRequested = false
            Task { await self.syncNow() }
        }
        return ok
    }

    private func runOnce(_ engine: SyncEngine) async -> Bool {
        status = .syncing
        do {
            let report = try await engine.sync()
            lastSync = Date()
            status = .idle
            hasUnsentChanges = false
            loadedOnce = true
            reload()
            if !report.deferred.isEmpty {
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    await self.syncNow()
                }
            }
            return true
        } catch RemoteError.offline {
            status = .offline
        } catch RemoteError.unauthorized {
            status = .authExpired
        } catch RemoteError.rateLimited {
            status = .error(L("요청이 많아 잠시 쉬어요"))
        } catch RemoteError.conflict {
            status = .error(L("다른 기기와 동시에 고쳐서 합치지 못했어요"))
        } catch RemoteError.other(let message) {
            status = .error(message)
        } catch {
            status = .error((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
        return false
    }
}

#if DEBUG
extension AppModel {
    fileprivate func seedDemo() {
        demo = true
        loadedOnce = true
        lastSync = Date()
        let t = JournalClock().journalDate(for: Date())
        let folder = repository.folder
        try? folder.write(JournalRepository.fileName(for: t), """
        - [ ] 보고서 초안 작성 📅 \(t.adding(days: 3)) (↻2)
        - [ ] 치과 예약 전화
        - [ ] 세금 신고 📅 \(t.adding(days: -1)) (↻3)
        - [x] 운동 30분
        - [ ] 장보기 📅 \(t)
        - [ ] 책 반납 📅 \(t.adding(days: 1))

        """)
        try? folder.write(JournalRepository.inboxFileName, "- 우유 📅 \(t.adding(days: 2))\n- 택배 찾기\n")
    }
}
#endif

// MARK: - 날짜 도움

extension JournalDate {
    init(date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    /// 그날 정오(달력·선택기 표시용).
    func noon(calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    /// `other`까지 며칠(뒤면 양수).
    func days(to other: JournalDate) -> Int {
        Calendar.current.dateComponents([.day], from: noon(), to: other.noon()).day ?? 0
    }

    func formatted(_ format: String) -> String {
        let f = DateFormatter()
        f.locale = Loc.current.locale
        f.dateFormat = format
        return f.string(from: noon())
    }
}
