import AppKit
import BulletCore
import Observation

/// Dropbox 동기화를 언제 돌릴지 정하고, 상태를 화면에 알린다.
///
/// 동기화 시점: 맥에서 파일이 바뀔 때(1.5초 모아서), Dropbox 변경 알림(longpoll), 5분마다, 잠자기 해제, 아침 정리 직전.
@MainActor
@Observable
final class SyncCoordinator {
    enum Status: Equatable {
        case disconnected
        case connecting
        case syncing
        case idle
        case offline(since: Date)
        case authExpired
        case error(String)
    }

    private(set) var status: Status = .disconnected
    private(set) var lastSync: Date?

    /// 동기화로 로컬 파일이 바뀌었을 때(화면을 다시 읽게).
    @ObservationIgnored var onLocalFilesChanged: (() -> Void)?

    @ObservationIgnored private let folder: JournalFolder
    @ObservationIgnored private let rootFolder: String
    @ObservationIgnored private let stateURL: URL
    @ObservationIgnored private var tokens: DropboxTokens?
    @ObservationIgnored private var client: DropboxClient?
    @ObservationIgnored private var engine: SyncEngine?
    @ObservationIgnored private var running: Task<Bool, Never>?
    @ObservationIgnored private var rerunRequested = false
    @ObservationIgnored private var longpollTask: Task<Void, Never>?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var debounce: Task<Void, Never>?
    @ObservationIgnored private var lastSignature = ""
    @ObservationIgnored private var notifiedIssue: String?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    static let offlineIssueAfter: TimeInterval = 30 * 60

    init(folder: JournalFolder, rootFolder: String, stateURL: URL) {
        self.folder = folder
        self.rootFolder = rootFolder
        self.stateURL = stateURL
        if let refresh = TokenStore.load() {
            setUp(refreshToken: refresh)
        }
    }

    var isConnected: Bool { engine != nil }

    /// 메뉴 막대 빨간 점을 띄울 문제인가.
    var hasIssue: Bool {
        switch status {
        case .authExpired, .error: true
        case .offline(let since): Date().timeIntervalSince(since) >= Self.offlineIssueAfter
        default: false
        }
    }

    var statusText: String {
        switch status {
        case .disconnected: L("Dropbox 연결 안 됨")
        case .connecting: L("Dropbox 연결 중… (브라우저에서 승인해 주세요)")
        case .syncing: L("동기화 중…")
        case .idle:
            if let lastSync { L("동기화됨 · %@", Self.relative(lastSync)) } else { L("동기화 대기") }
        case .offline(let since): L("오프라인 · %@부터", Self.relative(since))
        case .authExpired: L("Dropbox 로그인이 만료됐어요")
        case .error(let message): L("동기화 문제: %@", message)
        }
    }

    private static func relative(_ date: Date) -> String {
        let seconds = Int(Date().timeIntervalSince(date))
        if seconds < 60 { return L("방금") }
        if seconds < 3600 { return L("%d분 전", seconds / 60) }
        return L("%d시간 전", seconds / 3600)
    }

    // MARK: 연결

    func connect() {
        guard status != .connecting else { return }
        status = .connecting
        Task {
            do {
                let refresh = try await DropboxAuth.authorize()
                TokenStore.save(refresh)
                setUp(refreshToken: refresh)
                await syncNow()
            } catch {
                status = engine == nil ? .disconnected : status
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                Notifier.post(id: "dropbox-connect", title: L("Dropbox에 연결하지 못했어요"), body: message)
            }
        }
    }

    func disconnect() {
        let tokens = self.tokens
        Task { if let token = await tokens?.current() { await DropboxAuth.revoke(accessToken: token) } }
        TokenStore.delete()
        if let engine { Task { await engine.resetState() } }
        stop()
        status = .disconnected
        lastSync = nil
    }

    private func setUp(refreshToken: String) {
        stop()
        let tokens = DropboxTokens(refreshToken: refreshToken)
        let client = DropboxClient(rootFolder: rootFolder) { force in try await tokens.token(force: force) }
        self.tokens = tokens
        self.client = client
        self.engine = SyncEngine(folder: folder, remote: client, stateURL: stateURL)
        status = .idle

        watcher = FolderWatcher(url: folder.root) { [weak self] in self?.localMaybeChanged() }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { await self.syncNow() }
            }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { await self.syncNow() }
            }
        }
        startLongpoll()
    }

    private func stop() {
        longpollTask?.cancel()
        longpollTask = nil
        timer?.invalidate()
        timer = nil
        watcher?.stop()
        watcher = nil
        debounce?.cancel()
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        engine = nil
        client = nil
        tokens = nil
    }

    // MARK: 동기화

    /// 동기화를 한 번 돌린다. 이미 도는 중이면 그 결과를 기다리고, 끝난 뒤 한 번 더 돈다.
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
        let previous = status
        status = .syncing
        do {
            let report = try await engine.sync()
            lastSync = Date()
            status = .idle
            notifiedIssue = nil
            lastSignature = signature()
            if report.changedLocal { onLocalFilesChanged?() }
            if !report.deferred.isEmpty { scheduleSync(after: 2) }
            return true
        } catch RemoteError.offline {
            if case .offline(let since) = previous { status = .offline(since: since) } else { status = .offline(since: Date()) }
        } catch RemoteError.unauthorized {
            status = .authExpired
        } catch RemoteError.rateLimited(let retryAfter) {
            status = .error(L("요청이 많아 잠시 쉬어요"))
            scheduleSync(after: retryAfter)
        } catch {
            status = .error(Self.describe(error))
        }
        notifyIfNeeded()
        return false
    }

    /// 아침 정리 직전: 최대 10초 기다린다. 연결돼 있는데 맞추지 못했으면 true(오프라인 표시).
    func syncBeforeReview() async -> Bool {
        guard isConnected else { return false }
        let ok = await withTaskGroup(of: Bool?.self) { group in
            group.addTask { await self.syncNow() }
            group.addTask {
                try? await Task.sleep(for: .seconds(10))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        return ok != true
    }

    private func scheduleSync(after seconds: TimeInterval) {
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            await self.syncNow()
        }
    }

    /// 폴더 감시는 10초마다도 깨우므로, 실제로 바뀐 파일이 있을 때만 동기화한다.
    private func localMaybeChanged() {
        guard isConnected, running == nil else { return }
        if signature() != lastSignature { scheduleSync(after: 1.5) }
    }

    private func signature() -> String {
        let paths = (try? folder.listAll()) ?? []
        return paths.map { path -> String in
            let url = folder.root.appendingPathComponent(path)
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            return "\(path)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(values?.fileSize ?? 0)"
        }.joined(separator: "\n")
    }

    // MARK: Dropbox 변경 알림

    private func startLongpoll() {
        longpollTask?.cancel()
        guard let client else { return }
        longpollTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    guard let cursor = try await client.latestCursor() else {
                        try await Task.sleep(for: .seconds(60))  // 폴더가 아직 없음
                        continue
                    }
                    let (changes, backoff) = try await client.longpoll(cursor: cursor, timeout: 300)
                    if changes { await self?.syncNow() }
                    if let backoff { try await Task.sleep(for: .seconds(backoff)) }
                } catch is CancellationError {
                    return
                } catch {
                    try? await Task.sleep(for: .seconds(30))
                }
            }
        }
    }

    // MARK: 알림

    private func notifyIfNeeded() {
        let issue: (String, String)?
        switch status {
        case .authExpired: issue = ("auth", L("Dropbox 로그인이 만료됐어요. 메뉴에서 다시 연결해 주세요."))
        case .error(let message): issue = ("error", message)
        case .offline where hasIssue: issue = ("offline", L("30분 넘게 Dropbox와 동기화하지 못했어요."))
        default: issue = nil
        }
        guard let (kind, body) = issue, notifiedIssue != kind else { return }
        notifiedIssue = kind
        Notifier.post(id: "sync-\(kind)", title: L("불렛저널 동기화 문제"), body: body)
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case RemoteError.conflict: L("다른 기기와 동시에 고쳐서 합치지 못했어요")
        case RemoteError.notFound: L("Dropbox에서 파일을 찾지 못했어요")
        case RemoteError.invalidPath: L("잘못된 경로")
        case RemoteError.other(let message): message
        default: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
