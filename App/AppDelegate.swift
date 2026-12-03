import AppKit
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let quickAdd = Self("quickAdd", initial: .init(.space, modifiers: [.control, .option]))
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var floating: FloatingPanelController!
    private var reviewWindows: ReviewWindowController!
    private var quickAdd: QuickAddPanelController!
    private var statusItem: StatusItemController!
    private var settings: SettingsWindowController!
    private var lifecycle: LifecycleMonitor!

    func applicationDidFinishLaunching(_ notification: Notification) {
        LegacyMigration.runIfNeeded()
        let prefs = Preferences()
        model = AppModel(prefs: prefs)
        let sync = SyncCoordinator(
            folder: model.repository.folder,
            rootFolder: prefs.subfolderName,
            stateURL: Preferences.appSupportURL.appendingPathComponent("sync-state.json")
        )
        sync.onLocalFilesChanged = { [weak self] in self?.model.reload() }
        model.sync = sync
        floating = FloatingPanelController(model: model, prefs: prefs)
        reviewWindows = ReviewWindowController()
        quickAdd = QuickAddPanelController(model: model)
        settings = SettingsWindowController(model: model)
        statusItem = StatusItemController(model: model, floating: floating, quickAdd: quickAdd, settings: settings)

        model.onPresentReview = { [weak self] review in
            self?.floating.hideTemporarily()
            self?.quickAdd.hide()
            self?.reviewWindows.show(review)
        }
        model.onDismissReview = { [weak self] in
            self?.reviewWindows.hide()
            self?.floating.restoreAfterReview()
        }

        model.onDayStartChanged = { [weak self] in self?.lifecycle?.scheduleBoundary() }
        lifecycle = LifecycleMonitor(
            clock: { [weak self] in self?.model.clock ?? .init() },
            onActive: { [weak self] in self?.model.checkReview() },
            onDayBoundary: { [weak self] in self?.model.dayBoundaryPassed() }
        )

        KeyboardShortcuts.onKeyUp(for: .quickAdd) { [weak self] in
            self?.quickAdd.show()
        }

        Notifier.requestAuthorization()
        model.start()
        floating.showIfEnabled()
    }
}
