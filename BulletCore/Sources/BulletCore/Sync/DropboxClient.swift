import Foundation

/// Dropbox HTTP API로 할 일 폴더 하나(`/<rootFolder>`)만 다룬다.
/// 앱은 "App folder" 권한이라 Dropbox 쪽에서도 `Apps/<앱 이름>/` 밖은 볼 수 없다.
public struct DropboxClient: RemoteStore {
    /// 접근 토큰을 돌려준다. `forceRefresh`면 새로 발급받는다.
    public typealias TokenProvider = @Sendable (_ forceRefresh: Bool) async throws -> String

    private let rootFolder: String
    private let tokenProvider: TokenProvider
    private let session: URLSession

    public init(rootFolder: String, session: URLSession = .shared, tokenProvider: @escaping TokenProvider) {
        self.rootFolder = rootFolder.precomposedStringWithCanonicalMapping
        self.session = session
        self.tokenProvider = tokenProvider
    }

    /// 테스트용: 토큰을 고정값으로.
    init(rootFolder: String, tokenProvider: @escaping @Sendable () -> String) {
        self.init(rootFolder: rootFolder, tokenProvider: { _ in tokenProvider() })
    }

    private var rootPath: String { "/" + rootFolder }

    // MARK: 경로

    /// 상대 경로 → Dropbox 경로. 폴더 밖을 가리키면 거부한다.
    func remotePath(_ relative: String) throws -> String {
        let path = relative.precomposedStringWithCanonicalMapping
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.isEmpty, !path.hasPrefix("/"), parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw RemoteError.invalidPath
        }
        return rootPath + "/" + path
    }

    /// Dropbox 경로 → 상대 경로. 폴더 밖이면 nil.
    func relativePath(fromLower lower: String, display: String) -> String? {
        let prefix = rootPath.lowercased() + "/"
        guard lower.precomposedStringWithCanonicalMapping.hasPrefix(prefix.precomposedStringWithCanonicalMapping) else { return nil }
        let displayNFC = display.precomposedStringWithCanonicalMapping
        return String(displayNFC.dropFirst(prefix.count))
    }

    // MARK: RemoteStore

    public func list() async throws -> [RemoteFile] {
        var files: [RemoteFile] = []
        var body: [String: Any] = ["path": rootPath, "recursive": true, "include_deleted": false]
        var endpoint = "files/list_folder"
        while true {
            let json: [String: Any]
            do {
                json = try await rpc(endpoint, body)
            } catch RemoteError.notFound {
                return []  // 폴더가 아직 없음
            }
            for entry in json["entries"] as? [[String: Any]] ?? [] {
                guard entry[".tag"] as? String == "file", let file = remoteFile(entry) else { continue }
                files.append(file)
            }
            guard json["has_more"] as? Bool == true, let cursor = json["cursor"] as? String else { break }
            endpoint = "files/list_folder/continue"
            body = ["cursor": cursor]
        }
        return files
    }

    public func download(_ path: String) async throws -> (text: String, file: RemoteFile) {
        let arg = try Self.headerJSON(["path": try remotePath(path)])
        let (data, response) = try await send(host: "content", endpoint: "files/download", headers: ["Dropbox-API-Arg": arg], body: nil)
        guard let resultHeader = response.value(forHTTPHeaderField: "Dropbox-API-Result"),
              let meta = try JSONSerialization.jsonObject(with: Data(resultHeader.utf8)) as? [String: Any],
              let file = remoteFile(meta)
        else { throw RemoteError.other("download: 메타데이터 없음") }
        return (String(decoding: data, as: UTF8.self), file)
    }

    public func upload(_ path: String, text: String, replacing rev: String?) async throws -> RemoteFile {
        let mode: Any = rev.map { [".tag": "update", "update": $0] } ?? "add"
        let arg = try Self.headerJSON([
            "path": try remotePath(path), "mode": mode, "autorename": false, "strict_conflict": true, "mute": true,
        ])
        let (data, _) = try await send(
            host: "content", endpoint: "files/upload",
            headers: ["Dropbox-API-Arg": arg, "Content-Type": "application/octet-stream"],
            body: Data(text.utf8)
        )
        guard let meta = try JSONSerialization.jsonObject(with: data) as? [String: Any], let file = remoteFile(meta) else {
            throw RemoteError.other("upload: 응답 해석 실패")
        }
        return file
    }

    public func delete(_ path: String, rev: String?) async throws {
        var body: [String: Any] = ["path": try remotePath(path)]
        if let rev { body["parent_rev"] = rev }
        do {
            _ = try await rpc("files/delete_v2", body)
        } catch RemoteError.notFound {
            // 이미 없음
        }
    }

    // MARK: 변경 알림

    /// 폴더 변경을 기다리기 위한 커서. 폴더가 없으면 nil.
    public func latestCursor() async throws -> String? {
        do {
            let json = try await rpc("files/list_folder/get_latest_cursor", ["path": rootPath, "recursive": true, "include_deleted": true])
            return json["cursor"] as? String
        } catch RemoteError.notFound {
            return nil
        }
    }

    /// 변경이 생기거나 `timeout`초가 지날 때까지 기다린다. (변경 여부, 서버가 요청한 대기 시간)
    public func longpoll(cursor: String, timeout: Int) async throws -> (changes: Bool, backoff: TimeInterval?) {
        var request = URLRequest(url: URL(string: "https://notify.dropboxapi.com/2/files/list_folder/longpoll")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["cursor": cursor, "timeout": timeout])
        request.timeoutInterval = TimeInterval(timeout + 90)
        let (data, response) = try await perform(request)
        try Self.check(response, data)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        return (json["changes"] as? Bool ?? false, (json["backoff"] as? NSNumber)?.doubleValue)
    }

    // MARK: HTTP

    private func remoteFile(_ meta: [String: Any]) -> RemoteFile? {
        guard let lower = meta["path_lower"] as? String,
              let display = meta["path_display"] as? String,
              let rev = meta["rev"] as? String,
              let hash = meta["content_hash"] as? String,
              let path = relativePath(fromLower: lower, display: display)
        else { return nil }
        return RemoteFile(path: path, rev: rev, contentHash: hash)
    }

    private func rpc(_ endpoint: String, _ body: [String: Any]) async throws -> [String: Any] {
        let (data, _) = try await send(
            host: "api", endpoint: endpoint,
            headers: ["Content-Type": "application/json"],
            body: try JSONSerialization.data(withJSONObject: body)
        )
        if data.isEmpty { return [:] }
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    /// 401이면 토큰을 새로 받아 한 번 더 시도한다.
    private func send(host: String, endpoint: String, headers: [String: String], body: Data?) async throws -> (Data, HTTPURLResponse) {
        for attempt in 0..<2 {
            var request = URLRequest(url: URL(string: "https://\(host).dropboxapi.com/2/\(endpoint)")!)
            request.httpMethod = "POST"
            request.timeoutInterval = 30
            request.setValue("Bearer \(try await tokenProvider(attempt > 0))", forHTTPHeaderField: "Authorization")
            for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
            request.httpBody = body
            let (data, response) = try await perform(request)
            if response.statusCode == 401 && attempt == 0 { continue }
            try Self.check(response, data)
            return (data, response)
        }
        throw RemoteError.unauthorized
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw RemoteError.other("HTTP 응답 아님") }
            return (data, http)
        } catch let error as URLError {
            throw error.code == .cancelled ? CancellationError() as Error : RemoteError.offline
        }
    }

    static func check(_ response: HTTPURLResponse, _ data: Data) throws {
        switch response.statusCode {
        case 200..<300:
            return
        case 401:
            throw RemoteError.unauthorized
        case 409:
            let summary = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error_summary"] as? String ?? ""
            if summary.contains("conflict") { throw RemoteError.conflict }
            if summary.contains("not_found") { throw RemoteError.notFound }
            throw RemoteError.other(summary)
        case 429:
            let retry = Double(response.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 30
            throw RemoteError.rateLimited(retryAfter: retry)
        default:
            let text = String(decoding: data.prefix(200), as: UTF8.self)
            throw RemoteError.other("HTTP \(response.statusCode) \(text)")
        }
    }

    /// `Dropbox-API-Arg` 헤더용 JSON. HTTP 헤더는 ASCII만 되므로 한글 등은 \uXXXX로 바꾼다.
    static func headerJSON(_ object: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        var out = ""
        for scalar in String(decoding: data, as: UTF8.self).unicodeScalars {
            if scalar.isASCII {
                out.unicodeScalars.append(scalar)
            } else {
                for unit in String(scalar).utf16 { out += String(format: "\\u%04x", unit) }
            }
        }
        return out
    }
}
