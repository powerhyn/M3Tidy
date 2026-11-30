import Foundation

// MARK: - 원격 저장소

/// 원격 파일 하나. `path`는 할 일 폴더 기준 상대 경로(NFC).
public struct RemoteFile: Equatable, Sendable {
    public let path: String
    public let rev: String
    public let contentHash: String

    public init(path: String, rev: String, contentHash: String) {
        self.path = path
        self.rev = rev
        self.contentHash = contentHash
    }
}

public enum RemoteError: Error, Equatable, Sendable {
    /// 내가 본 버전과 원격 버전이 다르다(그 사이 다른 기기가 바꿈).
    case conflict
    case notFound
    /// 로그인이 만료되었거나 취소됨.
    case unauthorized
    case offline
    case rateLimited(retryAfter: TimeInterval)
    case invalidPath
    case other(String)
}

/// 할 일 폴더 하나만 다루는 원격 저장소. 경로는 모두 그 폴더 기준 상대 경로.
public protocol RemoteStore: Sendable {
    /// 폴더 아래 모든 파일(하위 폴더 포함). 폴더가 아직 없으면 빈 배열.
    func list() async throws -> [RemoteFile]
    func download(_ path: String) async throws -> (text: String, file: RemoteFile)
    /// `rev`가 nil이면 새 파일로 올린다(이미 있으면 `.conflict`). 있으면 그 버전일 때만 덮어쓴다.
    func upload(_ path: String, text: String, replacing rev: String?) async throws -> RemoteFile
    func delete(_ path: String, rev: String?) async throws
}

// MARK: - 동기화 상태

/// 파일마다 마지막으로 맞춘 버전과 그때의 내용(기준본). 3방향 병합의 기준이 된다.
struct SyncState: Codable {
    struct Entry: Codable {
        var path: String
        var rev: String
        var base: String
    }

    var version = 1
    var files: [String: Entry] = [:]

    static func key(_ path: String) -> String { path.precomposedStringWithCanonicalMapping.lowercased() }
}

public struct SyncReport: Equatable, Sendable {
    public var uploaded: [String] = []
    public var downloaded: [String] = []
    public var merged: [String] = []
    public var deletedLocal: [String] = []
    public var deletedRemote: [String] = []
    /// 동기화하는 사이 로컬 파일이 바뀌어 다음 번으로 미룬 파일.
    public var deferred: [String] = []

    public var isEmpty: Bool {
        uploaded.isEmpty && downloaded.isEmpty && merged.isEmpty && deletedLocal.isEmpty && deletedRemote.isEmpty && deferred.isEmpty
    }

    public var changedLocal: Bool { !downloaded.isEmpty || !merged.isEmpty || !deletedLocal.isEmpty }
}

// MARK: - 엔진

/// 로컬 할 일 폴더와 원격 폴더를 파일 단위로 맞춘다.
///
/// - 한쪽만 바뀌었으면 그쪽을 따른다.
/// - 양쪽이 바뀌었으면 줄 단위로 합쳐 양쪽에 쓴다.
/// - 올릴 때는 마지막으로 본 버전일 때만 덮어쓴다. 거절되면 다시 받아 합친 뒤 재시도한다.
/// - 로컬에 쓰기 직전 파일을 다시 읽어, 그 사이 앱이 고쳤으면 쓰지 않고 다음 번으로 미룬다.
public actor SyncEngine {
    private let folder: JournalFolder
    private let remote: RemoteStore
    private let stateURL: URL
    private var state: SyncState
    private static let maxConflictRetries = 3

    public init(folder: JournalFolder, remote: RemoteStore, stateURL: URL) {
        self.folder = folder
        self.remote = remote
        self.stateURL = stateURL
        if let data = try? Data(contentsOf: stateURL), let saved = try? JSONDecoder().decode(SyncState.self, from: data) {
            state = saved
        } else {
            state = SyncState()
        }
    }

    /// 동기화 기록을 지운다(Dropbox 연결을 끊을 때).
    public func resetState() {
        state = SyncState()
        try? FileManager.default.removeItem(at: stateURL)
    }

    @discardableResult
    public func sync() async throws -> SyncReport {
        var report = SyncReport()
        let remoteFiles = try await remote.list()
        let localPaths = try folder.listAll()

        var remoteByKey: [String: RemoteFile] = [:]
        for file in remoteFiles { remoteByKey[SyncState.key(file.path)] = file }
        var localByKey: [String: String] = [:]
        for path in localPaths { localByKey[SyncState.key(path)] = path }

        let keys = Set(remoteByKey.keys).union(localByKey.keys).union(state.files.keys).sorted()
        for key in keys {
            try await syncOne(key: key, localPath: localByKey[key], remoteFile: remoteByKey[key], report: &report)
        }
        return report
    }

    private func syncOne(key: String, localPath: String?, remoteFile: RemoteFile?, report: inout SyncReport) async throws {
        let entry = state.files[key]
        let path = localPath ?? remoteFile?.path ?? entry!.path
        let localText = try localPath.flatMap { try folder.read($0) }
        let localHash = localText.map(DropboxContentHash.hash)

        switch (localText, remoteFile, entry) {
        case (nil, nil, _):
            forget(key)

        // 처음 보는 파일
        case (let text?, nil, nil):
            try await upload(path, text: text, replacing: nil, key: key, report: &report)
        case (nil, let r?, nil):
            try await download(r, key: key, expectingLocal: nil, report: &report)
        case (let text?, let r?, nil):
            if localHash == r.contentHash {
                remember(key, path: path, rev: r.rev, base: text)
            } else {
                try await mergeAndPush(path: path, key: key, base: "", local: text, report: &report)
            }

        // 이전에 맞춘 적이 있는 파일
        case (let text?, let r?, let e?):
            let localChanged = localHash != DropboxContentHash.hash(e.base)
            let remoteChanged = r.rev != e.rev
            switch (localChanged, remoteChanged) {
            case (false, false):
                break
            case (true, false):
                try await upload(path, text: text, replacing: e.rev, key: key, report: &report)
            case (false, true):
                try await download(r, key: key, expectingLocal: text, report: &report)
            case (true, true):
                try await mergeAndPush(path: path, key: key, base: e.base, local: text, report: &report)
            }

        case (nil, let r?, let e?):  // 로컬에서 지움
            if r.rev == e.rev {
                try await remote.delete(r.path, rev: r.rev)
                forget(key)
                report.deletedRemote.append(r.path)
            } else {
                try await download(r, key: key, expectingLocal: nil, report: &report)  // 원격이 바뀌었으면 살린다
            }

        case (let text?, nil, let e?):  // 원격에서 지움
            if localHash == DropboxContentHash.hash(e.base) {
                if try folder.read(path) == text {
                    try folder.remove(path)
                    forget(key)
                    report.deletedLocal.append(path)
                } else {
                    report.deferred.append(path)
                }
            } else {
                forget(key)
                try await upload(path, text: text, replacing: nil, key: key, report: &report)  // 로컬이 바뀌었으면 살린다
            }
        }
    }

    // MARK: 동작

    private func upload(_ path: String, text: String, replacing rev: String?, key: String, report: inout SyncReport) async throws {
        do {
            let file = try await remote.upload(path, text: text, replacing: rev)
            remember(key, path: path, rev: file.rev, base: text)
            report.uploaded.append(path)
        } catch RemoteError.conflict {
            try await mergeAndPush(path: path, key: key, base: state.files[key]?.base ?? "", local: text, report: &report)
        }
    }

    private func download(_ file: RemoteFile, key: String, expectingLocal: String?, report: inout SyncReport) async throws {
        let (text, meta) = try await remote.download(file.path)
        let path = state.files[key]?.path ?? file.path
        guard try folder.read(path) == expectingLocal else {
            report.deferred.append(path)
            return
        }
        try folder.write(path, text)
        remember(key, path: path, rev: meta.rev, base: text)
        report.downloaded.append(path)
    }

    /// 원격 최신본을 받아 줄 단위로 합치고, 로컬에 쓴 뒤 그 버전 위에 올린다. 그 사이 또 바뀌면 다시 한다.
    private func mergeAndPush(path: String, key: String, base: String, local: String, report: inout SyncReport) async throws {
        var localText = local
        for _ in 0..<Self.maxConflictRetries {
            let (remoteText, meta) = try await remote.download(path)
            let merged = LineMerge.merge(base: base, local: localText, remote: remoteText)
            guard try folder.read(path) == localText else {
                report.deferred.append(path)
                return
            }
            if merged != localText {
                try folder.write(path, merged)
                localText = merged
            }
            if merged == remoteText {
                remember(key, path: path, rev: meta.rev, base: merged)
                report.merged.append(path)
                return
            }
            do {
                let file = try await remote.upload(path, text: merged, replacing: meta.rev)
                remember(key, path: path, rev: file.rev, base: merged)
                report.merged.append(path)
                return
            } catch RemoteError.conflict {
                continue
            }
        }
        throw RemoteError.conflict
    }

    // MARK: 상태 저장

    private func remember(_ key: String, path: String, rev: String, base: String) {
        state.files[key] = .init(path: path, rev: rev, base: base)
        save()
    }

    private func forget(_ key: String) {
        guard state.files[key] != nil else { return }
        state.files[key] = nil
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: stateURL, options: .atomic)
    }
}
