import AppKit
import KeyboardShortcuts
import ServiceManagement
import SwiftUI

/// 설정 창: 언어, 하루 시작 시각(폰과 함께 씀), 로그인 시 자동 실행, 빠른 추가 단축키.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) {
        self.model = model
    }

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 300),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.delegate = self
            let host = NSHostingView(rootView: SettingsView(model: model))
            host.sizingOptions = [.preferredContentSize]
            window.contentView = host
            window.center()
            self.window = window
            // 언어를 바꾸면 창 제목도 바꾼다.
            observeChanges { [weak window] in window?.title = L("Tidy 설정") }
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// 로그인 시 자동 실행(SMAppService). 시스템 설정에서 바꿔도 따라가도록 매번 상태를 읽는다.
enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// 바꾸지 못하면 오류 문구를 돌려준다.
    static func set(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

struct SettingsView: View {
    let model: AppModel
    @Bindable private var language = LanguageStore.shared
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchError: String?

    var body: some View {
        VStack(spacing: 0) {
                row(L("언어")) {
                    Picker("", selection: $language.language) {
                        ForEach(AppLanguage.allCases) { Text($0.nativeName).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                divider
                row(L("하루 시작 시각"), note: L("이 시각 전은 전날로 봐요. Dropbox로 폰과 함께 써요.")) {
                    Picker("", selection: Binding(get: { model.dayStartHour }, set: { model.setDayStartHour($0) })) {
                        ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                divider
                row(L("로그인 시 자동 실행"), note: launchError) {
                    Toggle("", isOn: Binding(get: { launchAtLogin }, set: { value in
                        launchError = LaunchAtLogin.set(value).map { L("바꾸지 못했어요: %@", $0) }
                        launchAtLogin = LaunchAtLogin.isEnabled
                    }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
                divider
                row(L("빠른 추가 단축키")) {
                    KeyboardShortcuts.Recorder(for: .quickAdd)
                }
            }
        .card(padding: 14)
        .padding(20)
        .frame(width: 460)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .onAppear { launchAtLogin = LaunchAtLogin.isEnabled }
    }

    private var divider: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }

    private func row<Control: View>(_ title: String, note: String? = nil, @ViewBuilder control: () -> Control) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let note {
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control()
        }
        .padding(.vertical, 10)
    }
}
