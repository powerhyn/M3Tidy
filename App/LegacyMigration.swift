import Foundation

/// 옛 이름(M3BulletJournal)으로 쓰던 맥 앱의 데이터를 처음 한 번 가져온다.
///
/// - 설정·상태(UserDefaults): 플로팅 창 위치, 오늘 정리 여부, 언어, 단축키 등.
/// - 할 일 로컬 사본 폴더. 동기화 기록(sync-state.json)은 가져오지 않는다:
///   새 Dropbox 앱 폴더(Apps/M3Tidy)는 비어 있으니, 첫 동기화 때 로컬 사본을 그대로 올린다.
/// - Dropbox 로그인(키체인)은 새 앱 키라 가져오지 않는다. 다시 연결해야 한다.
/// 옛 폴더·설정은 지우지 않는다(되돌릴 수 있게).
enum LegacyMigration {
    static let legacyBundleID = "dev.meroomong.M3BulletJournal"
    static let legacyFolderName = "M3BulletJournal"
    private static let doneKey = "migratedFromM3BulletJournal"

    static func runIfNeeded(defaults: UserDefaults = .standard, fileManager: FileManager = .default) {
        guard !defaults.bool(forKey: doneKey) else { return }
        defer { defaults.set(true, forKey: doneKey) }

        // 1. 설정·상태: 새 쪽에 아직 없는 키만 옮긴다.
        if let old = defaults.persistentDomain(forName: legacyBundleID) {
            for (key, value) in old where defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
        }

        // 2. 할 일 로컬 사본: 새 폴더가 아직 없을 때만 복사한다.
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let oldRoot = support.appendingPathComponent(legacyFolderName, isDirectory: true)
        let newRoot = support.appendingPathComponent("M3Tidy", isDirectory: true)
        guard fileManager.fileExists(atPath: oldRoot.path), !fileManager.fileExists(atPath: newRoot.path) else { return }
        do {
            try fileManager.createDirectory(at: newRoot, withIntermediateDirectories: true)
            for item in try fileManager.contentsOfDirectory(at: oldRoot, includingPropertiesForKeys: nil)
            where item.lastPathComponent != "sync-state.json" {
                try fileManager.copyItem(at: item, to: newRoot.appendingPathComponent(item.lastPathComponent))
            }
        } catch {
            NSLog("Tidy: 옛 데이터를 가져오지 못했어요: \(error)")
        }
    }
}
