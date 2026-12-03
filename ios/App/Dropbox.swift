import AuthenticationServices
import BulletCore
import CryptoKit
import Foundation
import Security
import SwiftUI

enum DropboxConfig {
    /// 맥·안드로이드와 같은 App key. PKCE 방식이라 비밀값이 아니다.
    static let appKey = "7yt2h5chcu7ss1w"
    /// Dropbox 공식 모바일 SDK와 같은 방식의 리다이렉트(Info.plist의 URL 스킴).
    static let callbackScheme = "db-\(appKey)"
    static var redirectURI: String { "\(callbackScheme)://2/token" }
    /// 앱 폴더(Apps/M3BulletJournal) 안의 하위 폴더. 맥 기본값과 같다.
    static let rootFolder = "할일"
}

enum DropboxAuthError: LocalizedError {
    case cancelled
    case denied(String)
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .cancelled: "Cancelled"
        case .denied(let reason): reason
        case .badResponse(let reason): reason
        }
    }
}

// MARK: - 로그인 (OAuth PKCE)

enum DropboxAuth {
    /// 앱 안 브라우저에서 승인받고 재발급 토큰(refresh token)을 돌려준다.
    @MainActor
    static func authorize(using session: WebAuthenticationSession) async throws -> String {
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

        let callback: URL
        do {
            callback = try await session.authenticate(using: components.url!, callbackURLScheme: DropboxConfig.callbackScheme)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            throw DropboxAuthError.cancelled
        }

        var query: [String: String] = [:]
        for item in URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
            query[item.name] = item.value ?? ""
        }
        if let error = query["error"] {
            throw error == "access_denied" ? DropboxAuthError.cancelled : DropboxAuthError.denied(query["error_description"] ?? error)
        }
        guard query["state"] == state, let code = query["code"] else {
            throw DropboxAuthError.badResponse("state/code mismatch")
        }

        let json = try await tokenRequest([
            "code": code,
            "grant_type": "authorization_code",
            "client_id": DropboxConfig.appKey,
            "code_verifier": verifier,
            "redirect_uri": DropboxConfig.redirectURI,
        ])
        guard let refresh = json["refresh_token"] as? String else { throw DropboxAuthError.badResponse("no refresh_token") }
        return refresh
    }

    /// 재발급 토큰으로 접근 토큰을 받는다. (토큰, 유효 시간)
    static func refresh(_ refreshToken: String) async throws -> (token: String, expiresIn: TimeInterval) {
        let json = try await tokenRequest([
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": DropboxConfig.appKey,
        ])
        guard let token = json["access_token"] as? String else { throw DropboxAuthError.badResponse("no access_token") }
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
            throw DropboxAuthError.denied(json["error_description"] as? String ?? json["error"] as? String ?? "HTTP error")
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

// MARK: - 토큰 보관

/// 재발급 토큰은 키체인에, 접근 토큰은 메모리에만 둔다.
enum TokenStore {
    private static let service = "dev.meroomong.M3BulletJournal.ios.dropbox"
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
