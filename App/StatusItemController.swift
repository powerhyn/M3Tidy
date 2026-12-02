import AppKit

/// 메뉴 막대 아이콘과 메뉴. ⌥ 키를 누른 채 열면 디버그 항목이 보인다.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let model: AppModel
    private let floating: FloatingPanelController
    private let quickAdd: QuickAddPanelController

    init(model: AppModel, floating: FloatingPanelController, quickAdd: QuickAddPanelController) {
        self.model = model
        self.floating = floating
        self.quickAdd = quickAdd
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        observeChanges { [weak self] in self?.updateIcon() }
    }

    private func updateIcon() {
        let hasIssue = model.hasIssue
        let pending = model.isReviewPending
        let remaining = model.remainingCount
        guard let button = item.button else { return }
        button.image = Self.icon(alert: hasIssue)
        // 남은 할 일이 있으면 아이콘 옆에 개수를 적는다.
        button.imagePosition = .imageLeading
        button.attributedTitle = remaining > 0
            ? NSAttributedString(string: "\(remaining)", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)])
            : NSAttributedString()
        button.toolTip = switch (hasIssue, pending, remaining) {
        case (true, _, _): "불렛저널 · 확인할 문제가 있어요"
        case (_, true, _): "불렛저널 · 아침 정리 전"
        case (_, _, 0): "불렛저널 · 오늘 할 일을 다 했어요"
        default: "불렛저널 · 남은 할 일 \(remaining)개"
        }
    }

    private static func icon(alert: Bool) -> NSImage {
        let base = NSImage(systemSymbolName: "checklist", accessibilityDescription: "불렛저널")!
        guard alert else {
            base.isTemplate = true
            return base
        }
        let size = NSSize(width: 20, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            // 템플릿 아이콘을 메뉴 막대 글자색으로 칠한 뒤 빨간 점을 얹는다.
            let iconRect = NSRect(x: 0, y: 0, width: 16, height: 16)
            base.draw(in: iconRect)
            NSColor.labelColor.set()
            iconRect.fill(using: .sourceAtop)
            NSColor.systemRed.setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.maxX - 7, y: rect.maxY - 7, width: 7, height: 7)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let option = NSEvent.modifierFlags.contains(.option)

        add(menu, floating.isVisible ? "플로팅 창 숨기기" : "플로팅 창 보이기") { [weak self] in self?.floating.toggleVisible() }
        add(menu, "빠른 추가…") { [weak self] in self?.quickAdd.show() }
        let review = add(menu, "지금 아침 정리") { [weak self] in self?.model.startReviewNow() }
        review.isEnabled = model.isReviewPending && model.review == nil
        menu.addItem(.separator())

        if !model.conflictCopies.isEmpty {
            add(menu, "⚠️ 충돌 사본 \(model.conflictCopies.count)개") { [weak self] in
                guard let self else { return }
                NSWorkspace.shared.open(self.model.folderURL)
            }
        }
        if let error = model.errorMessage {
            add(menu, "⚠️ \(error)") {}.isEnabled = false
        }
        addSyncItems(menu)
        menu.addItem(.separator())
        add(menu, "할 일 폴더 열기") { [weak self] in
            guard let self else { return }
            NSWorkspace.shared.open(self.model.folderURL)
        }

        if option {
            menu.addItem(.separator())
            let header = NSMenuItem(title: "디버그 (기록일 +\(model.debugDayOffset)일 · \(model.today))", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            add(menu, "날짜 하루 넘기기") { [weak self] in self?.model.debugAdvanceDay() }
        }

        menu.addItem(.separator())
        add(menu, "불렛저널 종료") { NSApp.terminate(nil) }
    }

    private func addSyncItems(_ menu: NSMenu) {
        guard let sync = model.sync else { return }
        if !sync.isConnected {
            let item = add(menu, sync.status == .connecting ? "Dropbox 연결 중…" : "Dropbox 연결…") { sync.connect() }
            item.isEnabled = sync.status != .connecting
            return
        }
        let header = NSMenuItem(title: (sync.hasIssue ? "⚠️ " : "") + "Dropbox · " + sync.statusText, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        if sync.status == .authExpired {
            add(menu, "Dropbox 다시 연결…") { sync.connect() }
        } else {
            add(menu, "지금 동기화") { Task { _ = await sync.syncNow() } }
        }
        add(menu, "Dropbox 연결 해제") { sync.disconnect() }
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: @escaping () -> Void) -> NSMenuItem {
        let menuItem = ClosureMenuItem(title: title, action: action)
        menu.addItem(menuItem)
        return menuItem
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, action handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func run() { handler() }
}
