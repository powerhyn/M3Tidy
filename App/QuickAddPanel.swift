import AppKit
import BulletCore
import SwiftUI

/// 전역 단축키로 여는 빠른 추가 창.
@MainActor
final class QuickAddPanelController: NSObject, NSWindowDelegate {
    @MainActor
    @Observable
    final class State {
        var text = ""
        var due: JournalDate?
        var picking = false
        var today = JournalDate(2000, 1, 1)
        var focusToken = 0
    }

    static let rowHeight: CGFloat = 68

    private let panel: FloatingPanel
    private let state = State()
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
        panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 68),
            styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView],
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
        panel.isReleasedWhenClosed = false
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.delegate = self
        let host = NSHostingView(rootView: QuickAddView(
            state: state,
            onSubmit: { [weak self] in self?.submit() },
            onCancel: { [weak self] in self?.hide() },
            onContentHeight: { [weak self] in self?.fitHeight(to: $0) }
        ))
        host.sizingOptions = []
        panel.contentView = host
    }

    func show() {
        guard model.review == nil else { return }  // 정리 화면에서는 그 화면에서 추가한다
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.maxY - visible.height * 0.25))
        }
        state.text = ""
        state.due = nil
        state.picking = false
        state.today = model.today
        panel.makeKeyAndOrderFront(nil)
        state.focusToken += 1
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func submit() {
        model.addTask(state.text, dueDate: state.due)
        state.text = ""
        state.due = nil
        hide()
    }

    /// 달력을 펼치면 아래로 늘어난다(위쪽 모서리는 그대로).
    private func fitHeight(to height: CGFloat) {
        let height = max(Self.rowHeight, height.rounded(.up))
        guard abs(panel.frame.height - height) > 0.5 else { return }
        var frame = panel.frame
        frame.origin.y += frame.height - height
        frame.size.height = height
        panel.setFrame(frame, display: true)
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }
}

struct QuickAddView: View {
    @Bindable var state: QuickAddPanelController.State
    let onSubmit: () -> Void
    let onCancel: () -> Void
    let onContentHeight: (CGFloat) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                AppBadge(size: 30)
                TextField(L("오늘 할 일 추가"), text: $state.text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.text)
                    .focused($focused)
                    .onSubmit(onSubmit)
                    .onExitCommand(perform: onCancel)
                DueButton(due: state.due, today: state.today) { state.picking.toggle() }
                Text(L("⏎ 저장 · esc 닫기"))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.horizontal, 18)
            .frame(height: QuickAddPanelController.rowHeight)
            if state.picking {
                DuePicker(due: $state.due, today: state.today) {
                    state.picking = false
                    focused = true
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { onContentHeight($0) }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.card)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.accentDecor).frame(height: 3) }
        .ignoresSafeArea()
        .onChange(of: state.focusToken) { focused = true }
        .onAppear { focused = true }
    }
}
