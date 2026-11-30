import CryptoKit
import Foundation
import Testing
@testable import BulletCore

// MARK: - 줄 단위 3방향 병합

@Suite("줄 단위 병합")
struct LineMergeTests {
    @Test func 폰은_받은편지함에_추가_맥은_처리한_줄_삭제() {
        let merged = LineMerge.merge(base: "- 우유\n- 빵\n", local: "- 빵\n", remote: "- 우유\n- 빵\n- 계란\n")
        #expect(merged == "- 빵\n- 계란\n")
    }

    @Test func 맥은_체크_폰은_새_항목() {
        let merged = LineMerge.merge(
            base: "- [ ] 가\n- [ ] 나\n",
            local: "- [x] 가\n- [ ] 나\n",
            remote: "- [ ] 가\n- [ ] 나\n- [ ] 다\n"
        )
        #expect(merged == "- [x] 가\n- [ ] 나\n- [ ] 다\n")
    }

    @Test func 양쪽이_서로_다른_줄을_체크() {
        let merged = LineMerge.merge(
            base: "- [ ] 가\n- [ ] 나\n- [ ] 다\n",
            local: "- [x] 가\n- [ ] 나\n- [ ] 다\n",
            remote: "- [ ] 가\n- [ ] 나\n- [x] 다\n"
        )
        #expect(merged == "- [x] 가\n- [ ] 나\n- [x] 다\n")
    }

    @Test func 양쪽이_같은_줄을_추가하면_한_번만() {
        let merged = LineMerge.merge(base: "- 가\n", local: "- 가\n- 나\n", remote: "- 가\n- 나\n")
        #expect(merged == "- 가\n- 나\n")
    }

    @Test func 한쪽만_바뀌었으면_그쪽_그대로() {
        #expect(LineMerge.merge(base: "a\n", local: "a\n", remote: "a\nb\n") == "a\nb\n")
        #expect(LineMerge.merge(base: "a\n", local: "a\nc\n", remote: "a\n") == "a\nc\n")
    }

    @Test func 기준본이_없으면_합집합() {
        let merged = LineMerge.merge(base: "", local: "- 가\n", remote: "- 나\n")
        #expect(merged == "- 나\n- 가\n")
    }

    @Test func 원격이_지운_줄을_로컬이_건드리지_않았으면_지운다() {
        let merged = LineMerge.merge(base: "- 가\n- 나\n", local: "- 가\n- 나\n- 다\n", remote: "- 나\n")
        #expect(merged == "- 나\n- 다\n")
    }
}

// MARK: - Dropbox content_hash

@Suite("Dropbox 파일 해시")
struct ContentHashTests {
    private func hex(_ d: some Sequence<UInt8>) -> String { d.map { String(format: "%02x", $0) }.joined() }

    @Test func 작은_파일은_블록_하나() {
        let data = Data("- [ ] 우유 사기\n".utf8)
        let expected = hex(SHA256.hash(data: Data(SHA256.hash(data: data))))
        #expect(DropboxContentHash.hash(data) == expected)
    }

    @Test func 빈_파일() {
        #expect(DropboxContentHash.hash(Data()) == hex(SHA256.hash(data: Data())))
    }

    @Test func 사_메가바이트마다_블록을_나눈다() {
        let block = 4 * 1024 * 1024
        let data = Data(repeating: 0x61, count: block + 10)
        let first = Data(SHA256.hash(data: data.prefix(block)))
        let second = Data(SHA256.hash(data: data.suffix(10)))
        #expect(DropboxContentHash.hash(data) == hex(SHA256.hash(data: first + second)))
    }
}

// MARK: - Dropbox 헤더

@Suite("Dropbox API 헤더")
struct DropboxHeaderTests {
    @Test func 한글_경로는_유니코드_이스케이프로_ASCII만_쓴다() throws {
        let header = try DropboxClient.headerJSON(["path": "/할일/받은편지함.md"])
        let allASCII = header.unicodeScalars.allSatisfy { $0.isASCII }
        #expect(allASCII)
        #expect(header.contains("\\ud560"))  // 할
        let decoded = try JSONSerialization.jsonObject(with: Data(header.utf8)) as? [String: String]
        #expect(decoded?["path"] == "/할일/받은편지함.md")
    }

    @Test func 원격_경로는_루트_아래로만() throws {
        let client = DropboxClient(rootFolder: "할일", tokenProvider: { "x" })
        #expect(try client.remotePath("받은편지함.md") == "/할일/받은편지함.md")
        #expect(try client.remotePath("보관/2026/2026-10-01.md") == "/할일/보관/2026/2026-10-01.md")
        #expect(throws: RemoteError.self) { try client.remotePath("../Enpass/vault.json") }
        #expect(throws: RemoteError.self) { try client.remotePath("/Apps/Enpass") }
        #expect(client.relativePath(fromLower: "/할일/보관/2026/a.md", display: "/할일/보관/2026/A.md") == "보관/2026/A.md")
        #expect(client.relativePath(fromLower: "/다른폴더/a.md", display: "/다른폴더/a.md") == nil)
    }
}

// MARK: - 동기화 엔진

/// 메모리 안의 가짜 Dropbox. 경로는 루트 기준 상대 경로.
actor FakeRemote: RemoteStore {
    var files: [String: (text: String, rev: Int)] = [:]
    var nextRev = 100
    var log: [String] = []
    /// 다음 업로드 직전에 원격 내용을 바꿔 충돌을 흉내 낸다.
    var interfereOnNextUpload: (path: String, text: String)?

    func set(_ path: String, _ text: String) {
        nextRev += 1
        files[path] = (text, nextRev)
    }

    func setInterference(_ path: String, _ text: String) { interfereOnNextUpload = (path, text) }

    private func meta(_ path: String) -> RemoteFile {
        let f = files[path]!
        return RemoteFile(path: path, rev: String(f.rev), contentHash: DropboxContentHash.hash(Data(f.text.utf8)))
    }

    func list() async throws -> [RemoteFile] { files.keys.sorted().map(meta) }

    func download(_ path: String) async throws -> (text: String, file: RemoteFile) {
        guard let f = files[path] else { throw RemoteError.notFound }
        log.append("download \(path)")
        return (f.text, meta(path))
    }

    func upload(_ path: String, text: String, replacing rev: String?) async throws -> RemoteFile {
        if let i = interfereOnNextUpload, i.path == path {
            interfereOnNextUpload = nil
            set(i.path, i.text)
        }
        if let rev {
            guard let f = files[path], String(f.rev) == rev else { throw RemoteError.conflict }
        } else if files[path] != nil {
            throw RemoteError.conflict
        }
        log.append("upload \(path)")
        set(path, text)
        return meta(path)
    }

    func delete(_ path: String, rev: String?) async throws {
        log.append("delete \(path)")
        files[path] = nil
    }

    func text(_ path: String) -> String? { files[path]?.text }
    func clearLog() { log = [] }
}

@Suite("동기화 엔진")
struct SyncEngineTests {
    struct Env {
        let folder: JournalFolder
        let remote = FakeRemote()
        let engine: SyncEngine
        let stateURL: URL

        init() throws {
            let base = FileManager.default.temporaryDirectory.appendingPathComponent("SyncTests-\(UUID().uuidString)")
            folder = try JournalFolder(root: base.appendingPathComponent("할일"))
            stateURL = base.appendingPathComponent("sync-state.json")
            engine = SyncEngine(folder: folder, remote: remote, stateURL: stateURL)
        }

        /// 앱을 다시 켠 것처럼 저장된 상태로 새 엔진을 만든다.
        func reopened() -> SyncEngine { SyncEngine(folder: folder, remote: remote, stateURL: stateURL) }
    }

    @Test func 처음_동기화하면_로컬_파일을_올린다() async throws {
        let env = try Env()
        try env.folder.write("2026-12-01.md", "- [ ] 가\n")
        try env.folder.write("보관/2026/2026-10-01.md", "- [x] 옛일\n")
        let report = try await env.engine.sync()
        #expect(await env.remote.text("2026-12-01.md") == "- [ ] 가\n")
        #expect(await env.remote.text("보관/2026/2026-10-01.md") == "- [x] 옛일\n")
        #expect(report.uploaded.sorted() == ["2026-12-01.md", "보관/2026/2026-10-01.md"])
    }

    @Test func 원격에만_있는_파일은_내려받는다() async throws {
        let env = try Env()
        await env.remote.set("받은편지함.md", "- 우유\n")
        try await env.engine.sync()
        #expect(try env.folder.read("받은편지함.md") == "- 우유\n")
    }

    @Test func 바뀐_것이_없으면_아무것도_안_한다() async throws {
        let env = try Env()
        try env.folder.write("a.md", "x\n")
        try await env.engine.sync()
        await env.remote.clearLog()
        let report = try await env.engine.sync()
        #expect(await env.remote.log.isEmpty)
        #expect(report.isEmpty)
    }

    @Test func 로컬만_바뀌면_올린다() async throws {
        let env = try Env()
        try env.folder.write("a.md", "- [ ] 가\n")
        try await env.engine.sync()
        try env.folder.write("a.md", "- [x] 가\n")
        try await env.engine.sync()
        #expect(await env.remote.text("a.md") == "- [x] 가\n")
    }

    @Test func 원격만_바뀌면_받는다() async throws {
        let env = try Env()
        try env.folder.write("받은편지함.md", "- 우유\n")
        try await env.engine.sync()
        await env.remote.set("받은편지함.md", "- 우유\n- 계란\n")
        try await env.engine.sync()
        #expect(try env.folder.read("받은편지함.md") == "- 우유\n- 계란\n")
    }

    @Test func 양쪽이_바뀌면_줄_단위로_합쳐_양쪽에_쓴다() async throws {
        let env = try Env()
        try env.folder.write("받은편지함.md", "- 우유\n- 빵\n")
        try await env.engine.sync()
        // 폰: 계란 추가 / 맥: 우유 처리
        await env.remote.set("받은편지함.md", "- 우유\n- 빵\n- 계란\n")
        try env.folder.write("받은편지함.md", "- 빵\n")
        let report = try await env.engine.sync()
        #expect(try env.folder.read("받은편지함.md") == "- 빵\n- 계란\n")
        #expect(await env.remote.text("받은편지함.md") == "- 빵\n- 계란\n")
        #expect(report.merged == ["받은편지함.md"])
    }

    @Test func 올리는_순간_원격이_바뀌면_다시_받아_합친다() async throws {
        let env = try Env()
        try env.folder.write("받은편지함.md", "- 우유\n")
        try await env.engine.sync()
        try env.folder.write("받은편지함.md", "")
        await env.remote.setInterference("받은편지함.md", "- 우유\n- 계란\n")
        try await env.engine.sync()
        #expect(await env.remote.text("받은편지함.md") == "- 계란\n")
        #expect(try env.folder.read("받은편지함.md") == "- 계란\n")
    }

    @Test func 로컬에서_지우면_원격도_지운다_보관_이동() async throws {
        let env = try Env()
        try env.folder.write("2026-10-01.md", "x\n")
        try await env.engine.sync()
        try env.folder.move("2026-10-01.md", to: "보관/2026/2026-10-01.md")
        try await env.engine.sync()
        #expect(await env.remote.text("2026-10-01.md") == nil)
        #expect(await env.remote.text("보관/2026/2026-10-01.md") == "x\n")
    }

    @Test func 원격에서_지웠고_로컬이_그대로면_로컬도_지운다() async throws {
        let env = try Env()
        try env.folder.write("a.md", "x\n")
        try await env.engine.sync()
        try await env.remote.delete("a.md", rev: nil)
        try await env.engine.sync()
        #expect(try env.folder.read("a.md") == nil)
    }

    @Test func 원격에서_지웠어도_로컬이_바뀌었으면_살린다() async throws {
        let env = try Env()
        try env.folder.write("a.md", "x\n")
        try await env.engine.sync()
        try await env.remote.delete("a.md", rev: nil)
        try env.folder.write("a.md", "x\ny\n")
        try await env.engine.sync()
        #expect(await env.remote.text("a.md") == "x\ny\n")
        #expect(try env.folder.read("a.md") == "x\ny\n")
    }

    @Test func 양쪽에_처음부터_다른_내용이_있으면_합친다() async throws {
        let env = try Env()
        try env.folder.write("받은편지함.md", "- 맥에서\n")
        await env.remote.set("받은편지함.md", "- 폰에서\n")
        try await env.engine.sync()
        #expect(try env.folder.read("받은편지함.md") == "- 폰에서\n- 맥에서\n")
        #expect(await env.remote.text("받은편지함.md") == "- 폰에서\n- 맥에서\n")
    }

    @Test func 상태는_다시_켜도_유지된다() async throws {
        let env = try Env()
        try env.folder.write("a.md", "x\n")
        try await env.engine.sync()
        await env.remote.clearLog()
        try await env.reopened().sync()
        #expect(await env.remote.log.isEmpty)
    }

    @Test func 숨김_파일은_올리지_않는다() async throws {
        let env = try Env()
        try "x".write(to: env.folder.root.appendingPathComponent(".DS_Store"), atomically: true, encoding: .utf8)
        try env.folder.write("a.md", "x\n")
        try await env.engine.sync()
        #expect(await env.remote.files.keys.sorted() == ["a.md"])
    }
}

@Suite("로컬 폴더 전체 목록")
struct JournalFolderListAllTests {
    @Test func 하위_폴더까지_숨김_제외하고_나열() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ListAll-\(UUID().uuidString)")
        let folder = try JournalFolder(root: root)
        try folder.write("a.md", "")
        try folder.write("보관/2026/b.md", "")
        try "x".write(to: root.appendingPathComponent(".hidden"), atomically: true, encoding: .utf8)
        #expect(try folder.listAll() == ["a.md", "보관/2026/b.md"])
    }

    @Test func 지우기() throws {
        let folder = try JournalFolder(root: FileManager.default.temporaryDirectory.appendingPathComponent("Del-\(UUID().uuidString)"))
        try folder.write("a.md", "x")
        try folder.remove("a.md")
        #expect(try folder.read("a.md") == nil)
        try folder.remove("없는파일.md")  // 없어도 오류 아님
    }
}
