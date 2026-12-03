import Foundation

/// 맥·폰이 Dropbox로 함께 쓰는 설정. 할 일 폴더의 `설정.md`에 `키: 값` 줄로 적는다.
/// 줄 단위 파일이라 동기화 병합이 쉽고, 앱이 모르는 줄은 그대로 둔다.
///
/// ```
/// # Tidy 설정 (맥·폰이 함께 써요)
/// day-start-hour: 6
/// ```
public struct SharedSettings: Equatable, Sendable {
    public static let fileName = "설정.md"
    public static let defaultDayStartHour = 6
    static let header = "# Tidy 설정 (맥·폰이 함께 써요)"
    static let dayStartKey = "day-start-hour"

    /// 하루가 시작되는(리셋되는) 시각, 0~23시.
    public var dayStartHour: Int

    public init(dayStartHour: Int = SharedSettings.defaultDayStartHour) {
        self.dayStartHour = Self.clampHour(dayStartHour)
    }

    public init(parsing text: String) {
        self.init()
        for line in splitLines(text) {
            guard let (key, value) = Self.pair(line), key == Self.dayStartKey,
                  let hour = Int(value), (0...23).contains(hour) else { continue }
            dayStartHour = hour
        }
    }

    /// `current`(지금 파일 내용)에서 아는 키의 줄만 바꾸고, 없으면 덧붙인다.
    public func serialized(updating current: String?) -> String {
        var lines = splitLines(current ?? "")
        let value = "\(Self.dayStartKey): \(dayStartHour)"
        if let i = lines.firstIndex(where: { Self.pair($0)?.key == Self.dayStartKey }) {
            lines[i] = value
        } else {
            if lines.isEmpty { lines.append(Self.header) }
            lines.append(value)
        }
        return joinLines(lines)
    }

    static func pair(_ line: String) -> (key: String, value: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.hasPrefix("#"), let colon = trimmed.firstIndex(of: ":") else { return nil }
        let key = trimmed[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
        let value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return key.isEmpty ? nil : (key, value)
    }

    static func clampHour(_ hour: Int) -> Int { min(23, max(0, hour)) }
}
