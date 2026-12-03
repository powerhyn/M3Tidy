#if DEBUG
import AppKit
import SwiftUI
import TidyCore

/// 디버그 빌드 전용: 견본 데이터로 화면을 PNG로 그려 디자인을 확인한다.
/// `TIDY_SNAPSHOT_DIR=/경로 M3Tidy.app/Contents/MacOS/M3Tidy`
/// 실제 데이터 폴더와 설정은 건드리지 않는다(임시 폴더 사용, 읽기만).
@MainActor
enum Snapshots {
    static func runIfRequested() -> Bool {
        guard let dir = ProcessInfo.processInfo.environment["TIDY_SNAPSHOT_DIR"] else { return false }
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        NSApplication.shared.setActivationPolicy(.prohibited)

        if let code = ProcessInfo.processInfo.environment["TIDY_SNAPSHOT_LANG"], let language = AppLanguage(rawValue: code) {
            LanguageStore.shared.setTemporarily(language)
        }
        let today = JournalClock().journalDate(for: Date())
        let yesterday = today.adding(days: -1)

        func review(_ mode: ReviewModel.Mode, decided: Bool) -> ReviewModel {
            var session = ReviewSession(
                today: today,
                lastDay: (yesterday, DayDocument(parsing: """
                - [ ] 분기 보고서 초안 작성 📅 \(today.adding(days: 2)) (↻2)
                - [x] 치과 예약 전화
                - [ ] 오래 묵은 블로그 글 정리 (↻4)
                - [ ] 세탁소에서 코트 찾기
                """)),
                scheduled: ScheduledDocument(parsing: "- [ ] \(yesterday) | 종합소득세 서류 준비 (↻1)\n"),
                inbox: InboxDocument(parsing: "- 우유 사기\n- 엄마한테 전화\n"),
                existingToday: nil
            )
            if decided {
                try? session.decide(2, .migrate(text: "세탁소에서 코트 찾기"))
                try? session.decide(4, .addToday)
                session.addNew("운동 30분")
                session.addNew("연말 정산 서류 제출", dueDate: today.adding(days: 9))
            }
            let model = ReviewModel(session: session, existingToday: [], threshold: 0.8, offline: false, canSnooze: true)
            model.mode = mode
            if case .migrate(let id) = mode { model.setTyped(id, "분기 보고서 초") }
            return model
        }

        let reviewSize = NSSize(width: 1512, height: 945)
        for dark in [false, true] {
            let suffix = dark ? "dark" : "light"
            render(ReviewView(model: review(.overview, decided: true)), size: reviewSize, dark: dark, to: out.appendingPathComponent("review-\(suffix).png"))
            render(ReviewView(model: review(.migrate(0), decided: false)), size: reviewSize, dark: dark, to: out.appendingPathComponent("review-migrate-\(suffix).png"))
            render(ReviewView(model: review(.postpone(1), decided: false)), size: reviewSize, dark: dark, to: out.appendingPathComponent("review-postpone-\(suffix).png"))
        }

        // 플로팅 창: 임시 폴더에 견본 파일
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tidy-snapshot-\(UUID().uuidString)")
        if let f = try? JournalFolder(root: folder) {
            try? f.write(JournalRepository.fileName(for: today), """
            - [ ] 분기 보고서 초안 작성 📅 \(today.adding(days: 3)) (↻3)
            - [ ] 세탁소에서 코트 찾기 📅 \(today) (↻1)
            - [ ] 운동 30분
            - [ ] 은행 앱으로 자동이체 변경 📅 \(today.adding(days: -1))
            - [ ] 연말 정산 서류 제출 📅 \(today.adding(days: 12))
            - [ ] 이메일 답장
            - [x] 우유 사기
            - [x] 엄마한테 전화

            """)
            try? f.write(JournalRepository.inboxFileName, "- 택배 반품 신청 📅 \(today.adding(days: 1))\n")
        }
        var state = ReviewScheduleState()
        state.markCompleted(on: today)
        let app = AppModel(prefs: Preferences(), folderURL: folder, schedule: state)
        app.reload()
        for dark in [false, true] {
            let suffix = dark ? "dark" : "light"
            for collapsed in [false, true] {
                renderFloating(app: app, collapsed: collapsed, dark: dark,
                               to: out.appendingPathComponent(collapsed ? "floating-collapsed-\(suffix).png" : "floating-\(suffix).png"))
            }
        }
        for dark in [false, true] {
            let suffix = dark ? "dark" : "light"
            let quick = QuickAddPanelController.State()
            quick.text = "치과 예약"
            quick.today = today
            quick.due = today.adding(days: 4)
            quick.picking = true
            renderFitting(QuickAddView(state: quick, onSubmit: {}, onCancel: {}, onContentHeight: { _ in }), width: 560, dark: dark, to: out.appendingPathComponent("quickadd-\(suffix).png"))
            renderFitting(SettingsView(model: app), width: 460, dark: dark, to: out.appendingPathComponent("settings-\(suffix).png"))
        }
        try? FileManager.default.removeItem(at: folder)
        print("스냅샷 저장: \(out.path)")
        return true
    }

    /// 실제 플로팅 창과 같은 모양의 창(감춘 제목 표시줄 포함)에 그리고, 내용 높이에 맞춘 뒤 찍는다.
    private static func renderFloating(app: AppModel, collapsed: Bool, dark: Bool, to url: URL) {
        let panel = FloatingPanelController.makePanel(width: 320, height: 400)
        panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        panel.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        let host = NSHostingView(rootView: FloatingView(
            model: app,
            initiallyCollapsed: collapsed,
            onSetCollapsed: { _ in },
            onContentHeight: { height in
                var frame = panel.frame
                frame.size.height = height.rounded(.up)
                panel.setFrame(frame, display: true)
            }
        ))
        host.sizingOptions = []
        panel.contentView = host
        panel.orderFrontRegardless()
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        let view = panel.contentView!
        // 화면 밖 창은 1배율이라, 레티나처럼 2배율 그림을 직접 만든다.
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(view.bounds.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return }
        rep.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        panel.orderOut(nil)
    }

    /// 내용 높이에 딱 맞춰 그린다(빈 여백 없이).
    private static func renderFitting<V: View>(_ view: V, width: CGFloat, dark: Bool, to url: URL) {
        let probe = NSHostingView(rootView: view.frame(width: width).fixedSize(horizontal: false, vertical: true))
        render(view, size: NSSize(width: width, height: ceil(probe.fittingSize.height)), dark: dark, to: url)
    }

    private static func render<V: View>(_ view: V, size: NSSize, dark: Bool, to url: URL) {
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        window.orderOut(nil)
    }
}
#endif
