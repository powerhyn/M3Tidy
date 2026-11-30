import AppKit
import SwiftUI
import BulletCore

/// 다른 앱을 쓰는 중에도 키 입력을 받을 수 있는 패널.
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// 항상 맨 위에 떠 있는 작은 창. 모든 Space와 전체화면 앱 위에도 보인다.
@MainActor
final class FloatingPanelController: NSObject, NSWindowDelegate {
    static let collapsedHeight: CGFloat = 44
    private static let autosaveName = "FloatingPanel"

    let panel: FloatingPanel
    private let model: AppModel
    private let prefs: Preferences
    private var hiddenForReview = false
    var onQuickAdd: (() -> Void)?

    init(model: AppModel, prefs: Preferences) {
        self.model = model
        self.prefs = prefs
        panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: prefs.floatingExpandedHeight),
            styleMask: [.titled, .resizable, .nonactivatingPanel, .fullSizeContentView, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 220, height: Self.collapsedHeight)
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.delegate = self

        let host = NSHostingView(rootView: FloatingView(model: model, controller: self))
        host.sizingOptions = []
        panel.contentView = host

        if !panel.setFrameUsingName(Self.autosaveName) {
            placeTopRight()
        }
        panel.setFrameAutosaveName(Self.autosaveName)
        applyCollapsed(prefs.floatingCollapsed, animate: false)
    }

    private func placeTopRight() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.maxX - size.width - 16, y: visible.maxY - size.height - 16))
    }

    // MARK: 보이기·숨기기

    var isVisible: Bool { panel.isVisible }

    func showIfEnabled() {
        if prefs.floatingVisible && model.review == nil { panel.orderFrontRegardless() }
    }

    func toggleVisible() {
        prefs.floatingVisible.toggle()
        if prefs.floatingVisible { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }

    func hideTemporarily() {
        hiddenForReview = true
        panel.orderOut(nil)
    }

    func restoreAfterReview() {
        hiddenForReview = false
        showIfEnabled()
    }

    // MARK: 접기·펼치기

    var isCollapsed: Bool { prefs.floatingCollapsed }

    func setCollapsed(_ collapsed: Bool) {
        guard collapsed != prefs.floatingCollapsed else { return }
        if collapsed { prefs.floatingExpandedHeight = panel.frame.height }
        prefs.floatingCollapsed = collapsed
        applyCollapsed(collapsed, animate: true)
    }

    private func applyCollapsed(_ collapsed: Bool, animate: Bool) {
        var frame = panel.frame
        let height = collapsed ? Self.collapsedHeight : max(prefs.floatingExpandedHeight, 160)
        frame.origin.y += frame.height - height  // 위쪽 모서리를 고정
        frame.size.height = height
        if collapsed {
            panel.minSize = NSSize(width: 220, height: Self.collapsedHeight)
            panel.maxSize = NSSize(width: 2000, height: Self.collapsedHeight)
        } else {
            panel.minSize = NSSize(width: 220, height: 160)
            panel.maxSize = NSSize(width: 2000, height: 4000)
        }
        panel.setFrame(frame, display: true, animate: animate)
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        if !prefs.floatingCollapsed { prefs.floatingExpandedHeight = panel.frame.height }
    }
}

// MARK: - 내용

struct FloatingView: View {
    let model: AppModel
    let controller: FloatingPanelController
    @State private var collapsed: Bool
    @State private var hideCompleted: Bool
    @State private var showInbox = true

    init(model: AppModel, controller: FloatingPanelController) {
        self.model = model
        self.controller = controller
        _collapsed = State(initialValue: controller.isCollapsed)
        _hideCompleted = State(initialValue: model.prefs.hideCompleted)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if !collapsed {
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        banners
                        TaskList(model: model, date: model.displayDate, document: model.displayDocument, hideCompleted: hideCompleted)
                        if model.displayDate != model.today && !model.todayDocument.tasks.isEmpty {
                            SectionTitle(text: "오늘 미리 적은 일")
                            TaskList(model: model, date: model.today, document: model.todayDocument, hideCompleted: hideCompleted)
                        }
                        if !model.inbox.items.isEmpty { inboxSection }
                    }
                    .padding(10)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.regularMaterial)
    }

    // MARK: 머리줄

    private var header: some View {
        HStack(spacing: 8) {
            if collapsed {
                Text("남은 \(model.remainingCount)")
                    .font(.headline)
                if !model.inbox.items.isEmpty {
                    Text("· 받은편지함 \(model.inbox.items.count)").foregroundStyle(.teal)
                }
                if model.hasIssue {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
            } else {
                Text(model.displayDate.longLabel).font(.headline)
                Text("남은 \(model.remainingCount)").foregroundStyle(.secondary)
            }
            Spacer()
            if !collapsed {
                iconButton(hideCompleted ? "eye.slash" : "eye", help: "완료 항목 숨기기") {
                    hideCompleted.toggle()
                    model.prefs.hideCompleted = hideCompleted
                }
                iconButton("plus", help: "할 일 추가") { controller.onQuickAdd?() }
            }
            iconButton(collapsed ? "chevron.down" : "chevron.up", help: collapsed ? "펼치기" : "접기") {
                collapsed.toggle()
                controller.setCollapsed(collapsed)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: FloatingPanelController.collapsedHeight)
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(.borderless)
            .help(help)
    }

    // MARK: 알림 띠

    @ViewBuilder
    private var banners: some View {
        if let end = model.snoozeEnds, model.isReviewPending, model.review == nil {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let minutes = max(0, Int(end.timeIntervalSince(context.date) / 60) + 1)
                Banner(text: "정리 대기 중 · \(minutes)분 남음", color: .orange, action: ("지금 정리", { model.startReviewNow() }))
            }
        } else if model.isReviewPending, model.review == nil {
            Banner(text: "새 날이에요. 다음 잠금 해제 때 정리해요.", color: .blue, action: ("지금 정리", { model.startReviewNow() }))
        }
        if !model.conflictCopies.isEmpty {
            Banner(text: "충돌 사본 \(model.conflictCopies.count)개: \(model.conflictCopies.joined(separator: ", "))", color: .red,
                   action: ("폴더 열기", { NSWorkspace.shared.open(model.folderURL) }))
        }
        if let error = model.errorMessage {
            Banner(text: error, color: .red, action: nil)
        }
    }

    // MARK: 받은편지함

    private var inboxSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                showInbox.toggle()
            } label: {
                HStack {
                    Image(systemName: showInbox ? "chevron.down" : "chevron.right")
                    Text("받은편지함 \(model.inbox.items.count)개").bold()
                }
                .foregroundStyle(.teal)
            }
            .buttonStyle(.plain)
            .padding(.top, 6)

            if showInbox {
                ForEach(Array(model.inbox.items.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.text)
                        HStack(spacing: 6) {
                            Button("오늘에 추가") { model.processInbox(item, .addToday) }
                            Button("완료") { model.processInbox(item, .markDone) }
                            Spacer()
                            Button("삭제") { model.processInbox(item, .delete) }
                                .buttonStyle(.link)
                        }
                        .controlSize(.small)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.teal.opacity(0.08)))
                }
            }
        }
    }
}

private struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.caption.bold()).foregroundStyle(.secondary).padding(.top, 6)
    }
}

private struct Banner: View {
    let text: String
    let color: Color
    let action: (String, () -> Void)?

    var body: some View {
        HStack(alignment: .top) {
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let action {
                Button(action.0, action: action.1).controlSize(.small)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(color.opacity(0.12)))
    }
}

/// 체크박스 목록. 미완료가 위, 완료는 취소선을 긋고 아래로.
private struct TaskList: View {
    let model: AppModel
    let date: JournalDate
    let document: DayDocument
    let hideCompleted: Bool
    @State private var editingID: UUID?
    @State private var editText = ""

    var body: some View {
        let entries = document.taskEntries
        let open = entries.filter { !$0.item.isDone }
        let done = hideCompleted ? [] : entries.filter { $0.item.isDone }
        VStack(alignment: .leading, spacing: 6) {
            if entries.isEmpty {
                Text("할 일이 없어요.").foregroundStyle(.secondary).font(.callout)
            }
            ForEach(open + done) { entry in
                row(entry)
            }
        }
    }

    private func row(_ entry: DayDocument.Entry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button {
                model.toggleDone(entry, on: date)
            } label: {
                Image(systemName: entry.item.isDone ? "checkmark.square.fill" : "square")
                    .foregroundStyle(entry.item.isDone ? .secondary : .primary)
            }
            .buttonStyle(.borderless)

            if editingID == entry.id {
                TextField("", text: $editText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        model.editText(entry, to: editText, on: date)
                        editingID = nil
                    }
                    .onExitCommand { editingID = nil }
            } else {
                Text(entry.item.text)
                    .strikethrough(entry.item.isDone)
                    .foregroundStyle(entry.item.isDone ? Color.secondary : (entry.item.isOverMigrated ? Color.red : Color.primary))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        editText = entry.item.text
                        editingID = entry.id
                    }
                    .contextMenu {
                        Button("수정") {
                            editText = entry.item.text
                            editingID = entry.id
                        }
                        Button("삭제", role: .destructive) { model.delete(entry, on: date) }
                    }
            }
            if entry.item.carryCount > 0 {
                Text("↻\(entry.item.carryCount)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
