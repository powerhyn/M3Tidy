import AppKit
import BulletCore

/// 잠금 해제·잠자기 해제·로그인을 감지하고, 하루 경계(06:00)에 알린다.
@MainActor
final class LifecycleMonitor {
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var boundaryTimer: Timer?
    private let clock: () -> JournalClock
    private let onActive: () -> Void
    private let onDayBoundary: () -> Void

    init(clock: @escaping () -> JournalClock, onActive: @escaping () -> Void, onDayBoundary: @escaping () -> Void) {
        self.clock = clock
        self.onActive = onActive
        self.onDayBoundary = onDayBoundary

        let distributed = DistributedNotificationCenter.default()
        add(distributed, Notification.Name("com.apple.screenIsUnlocked")) { $0.onActive() }

        let workspace = NSWorkspace.shared.notificationCenter
        // 사용자 전환으로 이 세션이 다시 활성화됨(로그인 포함).
        add(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.onActive() }
        // 잠자기에서 깨어남. 잠금 화면이 있으면 잠금 해제 알림을 기다린다.
        add(workspace, NSWorkspace.didWakeNotification) { monitor in
            monitor.scheduleBoundary()
            if !Self.isScreenLocked { monitor.onActive() }
        }
        add(workspace, NSWorkspace.screensDidWakeNotification) { monitor in
            if !Self.isScreenLocked { monitor.onActive() }
        }

        scheduleBoundary()
    }

    private func add(_ center: NotificationCenter, _ name: Notification.Name, _ handler: @escaping (LifecycleMonitor) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                handler(self)
            }
        }
        observers.append((center, token))
    }

    /// 잠자기 중에는 타이머가 멈추므로, 깨어날 때마다 다시 잡는다.
    func scheduleBoundary() {
        boundaryTimer?.invalidate()
        let fire = clock().nextBoundary(after: Date())
        let timer = Timer(fire: fire, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.onDayBoundary()
                self?.scheduleBoundary()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        boundaryTimer = timer
    }

    static var isScreenLocked: Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (info["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }
}
