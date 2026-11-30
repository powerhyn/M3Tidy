import AppKit
import SwiftUI

/// 테두리 없는 창도 키보드 입력을 받을 수 있게 한다.
final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// 아침 정리 화면. 모든 모니터를 덮고 ⌘Tab·Dock·메뉴 막대를 막는다.
@MainActor
final class ReviewWindowController {
    private var windows: [NSWindow] = []
    private var model: ReviewModel?
    private var observers: [NSObjectProtocol] = []

    func show(_ model: ReviewModel) {
        self.model = model
        buildWindows()
        lockDown()

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.buildWindows() }
        })
        // 어떻게든 다른 앱으로 넘어가면 다시 앞으로 가져온다.
        observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard self?.model != nil else { return }
                self?.lockDown()
            }
        })
    }

    func hide() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        model = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        NSApp.presentationOptions = []
    }

    private func buildWindows() {
        guard let model else { return }
        windows.forEach { $0.orderOut(nil) }
        windows = []

        for (index, screen) in NSScreen.screens.enumerated() {
            let isMain = index == 0  // 메뉴 막대가 있는 화면
            let window = KeyableWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.setFrame(screen.frame, display: false)
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.isReleasedWhenClosed = false
            window.hasShadow = false
            if isMain {
                window.backgroundColor = .windowBackgroundColor
                let host = NSHostingView(rootView: ReviewView(model: model))
                host.sizingOptions = []
                window.contentView = host
            } else {
                window.backgroundColor = NSColor.black.withAlphaComponent(0.88)
                window.isOpaque = false
            }
            window.orderFrontRegardless()
            windows.append(window)
        }
        windows.first?.makeKeyAndOrderFront(nil)
    }

    private func lockDown() {
        NSApp.activate()
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableHideApplication, .disableAppleMenu]
        windows.first?.makeKeyAndOrderFront(nil)
    }
}
