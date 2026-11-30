import CryptoKit
import Foundation

/// Dropbox의 content_hash: 4MB 블록마다 SHA-256, 그 값들을 이어 붙여 다시 SHA-256.
/// 내려받지 않고도 원격 파일이 로컬과 같은지 비교할 수 있다.
public enum DropboxContentHash {
    static let blockSize = 4 * 1024 * 1024

    public static func hash(_ data: Data) -> String {
        var concatenated = Data()
        var offset = data.startIndex
        while offset < data.endIndex {
            let end = data.index(offset, offsetBy: blockSize, limitedBy: data.endIndex) ?? data.endIndex
            concatenated.append(contentsOf: SHA256.hash(data: data[offset..<end]))
            offset = end
        }
        return SHA256.hash(data: concatenated).map { String(format: "%02x", $0) }.joined()
    }

    public static func hash(_ text: String) -> String { hash(Data(text.utf8)) }
}
