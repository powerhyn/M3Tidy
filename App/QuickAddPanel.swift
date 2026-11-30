import AppKit
import SwiftUI

/// 전역 단축키로 여는 빠른 추가 창.
@MainActor
final class QuickAddPanelController: NSObject, NSWindowDelegate {
    @MainActor
    @Observable
    final class State {
        var text = ""
        var focusToken = 0
    }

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
        let host = NSHostingView(rootView: QuickAddView(state: state, onSubmit: { [weak self] in self?.submit() }, onCancel: { [weak self] in self?.hide() }))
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
        panel.makeKeyAndOrderFront(nil)
        state.focusToken += 1
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func submit() {
        model.addTask(state.text)
        state.text = ""
        hide()
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }
}

private struct QuickAddView: View {
    @Bindable var state: QuickAddPanelController.State
    let onSubmit: () -> Void
    let onCancel: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            AppBadge(size: 30)
            TextField("오늘 할 일 추가", text: $state.text)
                .textFieldStyle(.plain)
                .font(.system(size: 20))
                .foregroundStyle(Theme.text)
                .focused($focused)
                .onSubmit(onSubmit)
                .onExitCommand(perform: onCancel)
            Text("⏎ 저장 · esc 닫기")
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.card)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.accentDecor).frame(height: 3) }
        .ignoresSafeArea()
        .onChange(of: state.focusToken) { focused = true }
        .onAppear { focused = true }
    }
}
