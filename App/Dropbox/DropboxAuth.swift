import AppKit
import BulletCore
import CryptoKit
import Foundation
import Network
import Security

enum DropboxConfig {
    /// Dropbox 개발자 콘솔의 App key. PKCE 방식이라 비밀값이 아니다(App secret은 쓰지 않는다).
    static let appKey = "7yt2h5chcu7ss1w"
    static let redirectPort: UInt16 = 53682
    static let redirectPath = "/dropbox-auth"
    static var redirectURI: String { "http://localhost:\(redirectPort)\(redirectPath)" }
}

enum DropboxAuthError: LocalizedError {
    case cancelled
    case timedOut
    case portInUse
    case denied(String)
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .cancelled: L("로그인을 취소했어요.")
        case .timedOut: L("5분 안에 로그인을 마치지 않았어요.")
        case .portInUse: L("로그인 응답을 받을 포트(%d)를 다른 프로그램이 쓰고 있어요.", Int(DropboxConfig.redirectPort))
        case .denied(let reason): L("Dropbox가 거절했어요: %@", reason)
        case .badResponse(let reason): L("Dropbox 응답을 이해하지 못했어요: %@", reason)
        }
    }
}

// MARK: - 로그인 (OAuth PKCE + 로컬 리다이렉트)

enum DropboxAuth {
    /// 브라우저에서 승인받고 재발급 토큰(refresh token)을 돌려준다.
    static func authorize() async throws -> String {
        let verifier = randomString(64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncoded
        let state = randomString(24)

        var components = URLComponents(string: "https://www.dropbox.com/oauth2/authorize")!
        components.queryItems = [
            .init(name: "client_id", value: DropboxConfig.appKey),
            .init(name: "response_type", value: "code"),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "redirect_uri", value: DropboxConfig.redirectURI),
            .init(name: "token_access_type", value: "offline"),
            .init(name: "state", value: state),
        ]

        let receiver = LoopbackReceiver(port: DropboxConfig.redirectPort, path: DropboxConfig.redirectPath)
        try receiver.start()
        defer { receiver.stop() }
        NSWorkspace.shared.open(components.url!)

        let query = try await receiver.waitForQuery(timeout: 300)
        if let error = query["error"] {
            throw error == "access_denied" ? DropboxAuthError.cancelled : DropboxAuthError.denied(query["error_description"] ?? error)
        }
        guard query["state"] == state, let code = query["code"] else {
            throw DropboxAuthError.badResponse("state 또는 code가 맞지 않아요")
        }

        let json = try await tokenRequest([
            "code": code,
            "grant_type": "authorization_code",
            "client_id": DropboxConfig.appKey,
            "code_verifier": verifier,
            "redirect_uri": DropboxConfig.redirectURI,
        ])
        guard let refresh = json["refresh_token"] as? String else { throw DropboxAuthError.badResponse("refresh_token 없음") }
        return refresh
    }

    /// 재발급 토큰으로 접근 토큰을 받는다. (토큰, 유효 시간)
    static func refresh(_ refreshToken: String) async throws -> (token: String, expiresIn: TimeInterval) {
        let json = try await tokenRequest([
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": DropboxConfig.appKey,
        ])
        guard let token = json["access_token"] as? String else { throw DropboxAuthError.badResponse("access_token 없음") }
        return (token, (json["expires_in"] as? NSNumber)?.doubleValue ?? 14_400)
    }

    /// 연결 해제 시 토큰을 무효로 만든다(실패해도 무시).
    static func revoke(accessToken: String) async {
        var request = URLRequest(url: URL(string: "https://api.dropboxapi.com/2/auth/token/revoke")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        _ = try? await URLSession.shared.data(for: request)
    }

    private static func tokenRequest(_ form: [String: String]) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "https://api.dropboxapi.com/oauth2/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        request.httpBody = form.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&").data(using: .utf8)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw RemoteError.offline
        }
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            // invalid_grant: 재발급 토큰이 취소·만료됨
            if json["error"] as? String == "invalid_grant" { throw RemoteError.unauthorized }
            throw DropboxAuthError.denied(json["error_description"] as? String ?? json["error"] as? String ?? "HTTP 오류")
        }
        return json
    }

    private static func randomString(_ length: Int) -> String {
        // SystemRandomNumberGenerator는 운영체제의 암호학적 난수를 쓰고, 실패 없이 고르게 뽑는다.
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var rng = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in chars.randomElement(using: &rng)! })
    }
}

private extension Data {
    var base64URLEncoded: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - 로컬 리다이렉트 받기

/// `http://localhost:<port><path>?...` 요청 하나를 받아 쿼리를 돌려준다. 루프백 인터페이스에서만 듣는다.
final class LoopbackReceiver: @unchecked Sendable {
    private let port: UInt16
    private let path: String
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "dropbox-auth-loopback")
    private var continuation: CheckedContinuation<[String: String], Error>?
    private let lock = NSLock()

    init(port: UInt16, path: String) {
        self.port = port
        self.path = path
    }

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        parameters.allowLocalEndpointReuse = true
        do {
            listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: port)!)
        } catch {
            throw DropboxAuthError.portInUse
        }
        listener?.newConnectionHandler = { [weak self] connection in self?.handle(connection) }
        listener?.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.finish(.failure(DropboxAuthError.portInUse)) }
        }
        listener?.start(queue: queue)
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    func waitForQuery(timeout: TimeInterval) async throws -> [String: String] {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            self.continuation = continuation
            lock.unlock()
            queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
                self?.finish(.failure(DropboxAuthError.timedOut))
            }
        }
    }

    private func finish(_ result: Result<[String: String], Error>) {
        lock.lock()
        let c = continuation
        continuation = nil
        lock.unlock()
        c?.resume(with: result)
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self else { return }
            let request = data.map { String(decoding: $0, as: UTF8.self) } ?? ""
            let target = request.split(separator: "\r\n").first?.split(separator: " ").dropFirst().first.map(String.init) ?? ""
            guard let components = URLComponents(string: "http://localhost" + target), components.path == self.path else {
                self.respond(connection, status: "404 Not Found", body: "")
                return
            }
            var query: [String: String] = [:]
            for item in components.queryItems ?? [] { query[item.name] = item.value ?? "" }
            let ok = query["code"] != nil
            self.respond(connection, status: "200 OK", body: Self.page(ok: ok))
            self.finish(.success(query))
        }
    }

    private func respond(_ connection: NWConnection, status: String, body: String) {
        let bytes = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(bytes.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + bytes, completion: .contentProcessed { _ in connection.cancel() })
    }

    private static func page(ok: Bool) -> String {
        let title = ok ? L("Dropbox에 연결했어요") : L("연결하지 못했어요")
        let body = ok ? L("이 창을 닫고 불렛저널로 돌아가세요.") : L("불렛저널 메뉴에서 다시 시도해 주세요.")
        return """
        <!doctype html><html><head><meta charset="utf-8"><title>\(L("불렛저널"))</title>
        <style>body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#F3F4F6;color:#1F2329;font-family:-apple-system,"Apple SD Gothic Neo",sans-serif}
        div{background:#fff;padding:40px 48px;border-radius:16px;box-shadow:0 10px 30px rgba(0,0,0,.1);text-align:center}
        h1{font-size:22px;margin:0 0 8px}p{margin:0;color:#6B7280}</style></head>
        <body><div><h1>\(title)</h1><p>\(body)</p></div></body></html>
        """
    }
}

// MARK: - 토큰 보관

/// 재발급 토큰은 키체인에, 접근 토큰은 메모리에만 둔다.
enum TokenStore {
    private static let service = "dev.meroomong.M3BulletJournal.dropbox"
    private static let account = "refresh_token"

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) {
        delete()
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrLabel as String: "불렛저널 Dropbox 연결",
            kSecValueData as String: Data(token.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        SecItemAdd(attributes as CFDictionary, nil)
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// 접근 토큰을 필요할 때 새로 받는다(만료 1분 전부터).
actor DropboxTokens {
    private let refreshToken: String
    private var accessToken: String?
    private var expiresAt = Date.distantPast

    init(refreshToken: String) {
        self.refreshToken = refreshToken
    }

    func token(force: Bool) async throws -> String {
        if !force, let accessToken, Date() < expiresAt.addingTimeInterval(-60) { return accessToken }
        let (token, expiresIn) = try await DropboxAuth.refresh(refreshToken)
        accessToken = token
        expiresAt = Date().addingTimeInterval(expiresIn)
        return token
    }

    func current() -> String? { accessToken }
}
