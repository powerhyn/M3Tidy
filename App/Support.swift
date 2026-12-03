import AppKit
import BulletCore
import Observation
import UserNotifications

// MARK: - 날짜 표시

extension JournalDate {
    init(date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    /// 그날 정오(달력·선택기 표시용).
    func noon(calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    /// 언어별 날짜 형식(템플릿을 그 언어 순서로 바꾼다). 한국어는 "12월 3일 (목)", "12/3 (목)".
    private static func format(_ date: JournalDate, template: String, korean: String) -> String {
        let language = AppLanguage.current
        let f = DateFormatter()
        f.locale = language.locale
        f.calendar = language.calendar
        if language == .ko {
            f.dateFormat = korean
        } else {
            f.setLocalizedDateFormatFromTemplate(template)
        }
        return f.string(from: date.noon())
    }

    var longLabel: String { Self.format(self, template: "MMMMdEEE", korean: "M월 d일 (E)") }
    var shortLabel: String { Self.format(self, template: "MdEEE", korean: "M/d (E)") }
    /// 달력 머리줄: "2026년 12월", "December 2026".
    var monthLabel: String { Self.format(self, template: "yMMMM", korean: "y년 M월") }

    /// `other`까지 며칠 남았나(지났으면 음수).
    func days(until other: JournalDate) -> Int {
        Calendar.current.dateComponents([.day], from: noon(), to: other.noon()).day ?? 0
    }
}

// MARK: - 마감 날짜 표시

enum DueStyle {
    case overdue, soon, later
}

extension JournalDate {
    /// 마감 칩 문구: 오늘 · 내일 · D-N(일주일 안) · 날짜, 지났으면 "N일 지남".
    func dueLabel(today: JournalDate) -> (text: String, style: DueStyle) {
        let left = today.days(until: self)
        switch left {
        case ..<0: return (L("%d일 지남", -left), .overdue)
        case 0: return (L("오늘까지"), .soon)
        case 1: return (L("내일까지"), .soon)
        case 2...6: return ("D-\(left)", .later)
        default: return (shortLabel, .later)
        }
    }
}

// MARK: - 알림

enum Notifier {
    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

// MARK: - SwiftUI 밖에서 @Observable 값 지켜보기

@MainActor
func observeChanges(_ apply: @escaping @MainActor () -> Void) {
    withObservationTracking {
        apply()
    } onChange: {
        Task { @MainActor in observeChanges(apply) }
    }
}

// MARK: - 폴더 감시

/// 폴더 안 파일이 바뀌면 알린다. 디렉터리 이벤트 + 10초 주기 확인(제자리 수정 대비).
@MainActor
final class FolderWatcher {
    private var source: DispatchSourceFileSystemObject?
    private var timer: Timer?

    init(url: URL, onChange: @escaping @MainActor () -> Void) {
        let fd = open(url.path, O_EVTONLY)
        if fd >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .delete, .rename, .extend, .attrib],
                queue: .main
            )
            source.setEventHandler { MainActor.assumeIsolated { onChange() } }
            source.setCancelHandler { close(fd) }
            source.resume()
            self.source = source
        }
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
            MainActor.assumeIsolated { onChange() }
        }
    }

    func stop() {
        source?.cancel()
        source = nil
        timer?.invalidate()
        timer = nil
    }
}
