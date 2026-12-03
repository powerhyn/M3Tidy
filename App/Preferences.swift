import Foundation
import BulletCore

/// UserDefaults에 저장하는 앱 설정과 상태.
@MainActor
final class Preferences {
    private let defaults = UserDefaults.standard

    static let appSupportURL: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("M3BulletJournal", isDirectory: true)

    static let defaultSubfolderName = "할일"

    var subfolderName: String {
        get { defaults.string(forKey: "subfolderName") ?? Self.defaultSubfolderName }
        set { defaults.set(newValue, forKey: "subfolderName") }
    }

    /// 맥 로컬 사본 폴더. Dropbox 동기화는 이 폴더를 기준으로 한다.
    var journalFolderURL: URL {
        Self.appSupportURL.appendingPathComponent(subfolderName, isDirectory: true)
    }

    /// 마지막으로 읽은 하루 시작 시각(원본은 할 일 폴더의 `설정.md`).
    var dayStartHour: Int {
        get { defaults.object(forKey: "dayStartHour") as? Int ?? SharedSettings.defaultDayStartHour }
        set { defaults.set(newValue, forKey: "dayStartHour") }
    }

    var similarityThreshold: Double {
        get { defaults.object(forKey: "similarityThreshold") as? Double ?? Similarity.defaultThreshold }
        set { defaults.set(newValue, forKey: "similarityThreshold") }
    }

    var scheduleState: ReviewScheduleState {
        get { decode("scheduleState") ?? ReviewScheduleState() }
        set { encode(newValue, "scheduleState") }
    }

    var reviewProgress: ReviewProgress? {
        get { decode("reviewProgress") }
        set { encode(newValue, "reviewProgress") }
    }

    var floatingVisible: Bool {
        get { defaults.object(forKey: "floatingVisible") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "floatingVisible") }
    }

    var floatingCollapsed: Bool {
        get { defaults.bool(forKey: "floatingCollapsed") }
        set { defaults.set(newValue, forKey: "floatingCollapsed") }
    }

    var hideCompleted: Bool {
        get { defaults.bool(forKey: "hideCompleted") }
        set { defaults.set(newValue, forKey: "hideCompleted") }
    }

    var floatingExpandedHeight: Double {
        get { defaults.object(forKey: "floatingExpandedHeight") as? Double ?? 380 }
        set { defaults.set(newValue, forKey: "floatingExpandedHeight") }
    }

    // MARK: -

    private func decode<T: Decodable>(_ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func encode<T: Encodable>(_ value: T?, _ key: String) {
        guard let value, let data = try? JSONEncoder().encode(value) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }
}
