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
    // 간격 기준: 창 가장자리 12, 묶음 사이 12, 줄 사이 6, 카드 안쪽 10.
    static let edge: CGFloat = 12
    static let sectionGap: CGFloat = 12
    static let rowGap: CGFloat = 6
    /// 눈에 보이는 여백을 맞추기 위한 보정: 머리줄 아이콘이 줄 가운데에 있어 들어가 보이는 만큼,
    /// 글자로 끝나는 줄의 글꼴 아래 여백만큼. (스냅샷 픽셀로 잰 값)
    static let iconInset: CGFloat = 2
    static let textDescent: CGFloat = 3

    /// 접힌 창: 머리줄(아이콘 버튼 높이) · 머리줄과 목록 사이 · 할 일 줄 높이.
    static let compactHeaderHeight: CGFloat = 26
    static let compactHeaderGap: CGFloat = 8
    static let compactCount = 3
    static let compactRowHeight: CGFloat = 30
    static let compactMoreHeight: CGFloat = 18

    /// 접힌 창 높이 추정값(실제 높이는 내용을 재서 맞춘다). 처음 그릴 때와 스냅샷에 쓴다.
    static func compactHeight(openCount: Int) -> CGFloat {
        let rows = max(1, min(openCount, compactCount))  // 0개면 "모두 끝냈어요" 한 줄
        let list = CGFloat(rows) * compactRowHeight + CGFloat(rows - 1) * rowGap
        let more = openCount > compactCount ? rowGap + compactMoreHeight : 0
        return (edge - iconInset) + compactHeaderHeight + compactHeaderGap + list + more + (edge - (openCount > compactCount ? textDescent : 0))
    }
    private static let autosaveName = "FloatingPanel"
    static let minWidth: CGFloat = 220

    /// 플로팅 창 모양: 제목 표시줄은 감추고(내용이 그 자리까지 씀) 모서리·그림자는 일반 창과 같게.
    static func makePanel(width: CGFloat, height: CGFloat) -> FloatingPanel {
        let panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .resizable, .nonactivatingPanel, .fullSizeContentView, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        return panel
    }

    let panel: FloatingPanel
    private let model: AppModel
    private let prefs: Preferences
    private var hiddenForReview = false

    init(model: AppModel, prefs: Preferences) {
        self.model = model
        self.prefs = prefs
        let initialHeight = prefs.floatingCollapsed
            ? Self.compactHeight(openCount: model.remainingCount)
            : prefs.floatingExpandedHeight
        panel = Self.makePanel(width: 320, height: initialHeight)
        super.init()
        panel.delegate = self

        let host = NSHostingView(rootView: FloatingView(
            model: model,
            initiallyCollapsed: prefs.floatingCollapsed,
            onSetCollapsed: { [weak self] in self?.setCollapsed($0) },
            onContentHeight: { [weak self] in self?.fitHeight(to: $0) }
        ))
        host.sizingOptions = []
        panel.contentView = host

        if !panel.setFrameUsingName(Self.autosaveName) {
            placeTopRight()
        }
        panel.setFrameAutosaveName(Self.autosaveName)
        setHeight(initialHeight)
    }

    private func placeTopRight() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.maxX - size.width - 16, y: visible.maxY - size.height - 16))
    }

    // MARK: 높이: 내용에 맞춘다

    /// 화면 높이의 80%까지는 내용 높이 그대로, 넘으면 그 안에서 스크롤.
    private var maxHeight: CGFloat {
        ((panel.screen ?? NSScreen.main)?.visibleFrame.height ?? 900) * 0.8
    }

    /// 내용(위아래 여백 포함)의 실제 높이를 받아 창 높이를 맞춘다. 위쪽 모서리는 그대로 둔다.
    func fitHeight(to contentHeight: CGFloat) {
        let height = min(contentHeight.rounded(.up), maxHeight)
        if !prefs.floatingCollapsed { prefs.floatingExpandedHeight = height }
        setHeight(height)
    }

    private func setHeight(_ height: CGFloat) {
        // 높이는 자동, 너비만 손으로 조절한다.
        panel.minSize = NSSize(width: Self.minWidth, height: height)
        panel.maxSize = NSSize(width: 2000, height: height)
        guard abs(panel.frame.height - height) > 0.5 else { return }
        var frame = panel.frame
        frame.origin.y += frame.height - height
        frame.size.height = height
        panel.setFrame(frame, display: true, animate: false)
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

    /// 높이는 바뀐 내용을 잰 뒤 fitHeight로 맞춰진다.
    func setCollapsed(_ collapsed: Bool) {
        guard collapsed != prefs.floatingCollapsed else { return }
        prefs.floatingCollapsed = collapsed
    }
}

// MARK: - 내용

struct FloatingView: View {
    let model: AppModel
    let onSetCollapsed: (Bool) -> Void
    /// 내용의 실제 높이(위아래 여백 포함). 창 높이를 여기에 맞춘다.
    let onContentHeight: (CGFloat) -> Void
    @State private var collapsed: Bool
    @State private var showCompleted: Bool
    @State private var showInbox = true
    @State private var newText = ""
    @State private var headerHeight: CGFloat = 0
    @State private var listHeight: CGFloat = 0

    init(model: AppModel, initiallyCollapsed: Bool, onSetCollapsed: @escaping (Bool) -> Void, onContentHeight: @escaping (CGFloat) -> Void) {
        self.model = model
        self.onSetCollapsed = onSetCollapsed
        self.onContentHeight = onContentHeight
        _collapsed = State(initialValue: initiallyCollapsed)
        _showCompleted = State(initialValue: !model.prefs.hideCompleted)
    }

    private var isToday: Bool { model.displayDate == model.today }

    var body: some View {
        Group {
            if collapsed {
                VStack(alignment: .leading, spacing: 0) {
                    collapsedHeader
                    compactBody
                }
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { onContentHeight($0) }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    expandedHeader
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { headerHeight = $0; reportExpanded() }
                    ScrollView {
                        expandedList
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { listHeight = $0; reportExpanded() }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        // 감춘 제목 표시줄 자리까지 내용을 채운다(그래야 위 여백이 정확히 12).
        .ignoresSafeArea()
    }

    private func reportExpanded() {
        guard !collapsed, headerHeight > 0, listHeight > 0 else { return }
        onContentHeight(headerHeight + listHeight)
    }

    private var expandedList: some View {
        VStack(alignment: .leading, spacing: FloatingPanelController.sectionGap) {
            banners
            DueAddField(placeholder: L("할 일 추가"), text: $newText, today: model.today) { text, due in
                model.addTask(text, dueDate: due)
                newText = ""
            }
            TaskSection(model: model, date: model.displayDate, document: model.displayDocument, showCompleted: $showCompleted) {
                model.prefs.hideCompleted = !showCompleted
            }
            if !isToday && !model.todayDocument.tasks.isEmpty {
                SectionLabel(text: L("오늘 미리 적은 일"), symbol: "sun.max", color: Theme.warning)
                TaskSection(model: model, date: model.today, document: model.todayDocument, showCompleted: $showCompleted) {
                    model.prefs.hideCompleted = !showCompleted
                }
            }
            if !model.inbox.items.isEmpty { inboxSection }
        }
        .padding(.horizontal, FloatingPanelController.edge)
        .padding(.bottom, FloatingPanelController.edge)
    }

    // MARK: 접힌 창 본문

    private var compactBody: some View {
        let open = model.openEntries
        let shown = Array(open.prefix(FloatingPanelController.compactCount))
        return VStack(alignment: .leading, spacing: FloatingPanelController.rowGap) {
            if open.isEmpty {
                Label(L("모두 끝냈어요!"), systemImage: "party.popper")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.success)
                    .frame(maxWidth: .infinity, minHeight: FloatingPanelController.compactRowHeight)
            }
            ForEach(shown, id: \.entry.id) { pair in
                CompactRow(model: model, entry: pair.entry, date: pair.date)
            }
            if open.count > shown.count {
                Button {
                    setCollapsed(false)
                } label: {
                    Text(L("+%d개 더 보기", open.count - shown.count))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(height: FloatingPanelController.compactMoreHeight)
                }
                .buttonStyle(.plain)
                .padding(.leading, 2)
            }
        }
        .padding(.horizontal, FloatingPanelController.edge)
        .padding(.bottom, FloatingPanelController.edge - (open.count > shown.count ? FloatingPanelController.textDescent : 0))
    }

    // MARK: 머리줄

    private var openCount: Int { model.remainingCount }
    private var doneCount: Int { model.displayDocument.tasks.filter(\.isDone).count }

    private var collapsedHeader: some View {
        HStack(spacing: 8) {
            AppBadge(size: 22)
            Text(L("남은 %d", openCount)).font(.system(size: 14, weight: .semibold))
            if !model.inbox.items.isEmpty {
                Chip(text: L("받은편지함 %d", model.inbox.items.count), color: Theme.inbox, symbol: "tray")
            }
            if model.hasIssue {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.accent)
            }
            Spacer()
            IconButton(symbol: "chevron.down", help: L("펼치기")) { setCollapsed(false) }
        }
        .frame(height: FloatingPanelController.compactHeaderHeight)
        .padding(.horizontal, FloatingPanelController.edge)
        .padding(.top, FloatingPanelController.edge - FloatingPanelController.iconInset)
        .padding(.bottom, FloatingPanelController.compactHeaderGap)
    }

    private var expandedHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                AppBadge(size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(isToday ? L("오늘") : L("정리 전")).font(.system(size: 16, weight: .bold))
                    Text(model.displayDate.longLabel).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                IconButton(symbol: "chevron.up", help: L("접기")) { setCollapsed(true) }
            }
            HStack(spacing: 0) {
                miniStat("\(openCount)", L("남음"), Theme.accent)
                miniStat("\(doneCount)", L("완료"), Theme.success)
                miniStat("\(model.inbox.items.count)", L("받은편지함"), model.inbox.items.isEmpty ? Theme.textTertiary : Theme.inbox)
            }
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(Theme.card))
        }
        .padding(.horizontal, FloatingPanelController.edge)
        .padding(.top, FloatingPanelController.edge - FloatingPanelController.iconInset)
        .padding(.bottom, FloatingPanelController.sectionGap)
    }

    private func miniStat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundStyle(color).monospacedDigit()
            Text(label).font(.system(size: 10)).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func setCollapsed(_ value: Bool) {
        collapsed = value
        onSetCollapsed(value)
    }

    // MARK: 알림 띠

    @ViewBuilder
    private var banners: some View {
        if let end = model.snoozeEnds, model.isReviewPending, model.review == nil {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let minutes = max(0, Int(end.timeIntervalSince(context.date) / 60) + 1)
                Banner(symbol: "clock", text: L("정리 대기 중 · %d분 남음", minutes), color: Theme.warning,
                       action: (L("지금 정리"), { model.startReviewNow() }))
            }
        } else if model.isReviewPending, model.review == nil {
            Banner(symbol: "sunrise", text: L("새 날이에요. 다음 잠금 해제 때 정리해요."), color: Theme.carried,
                   action: (L("지금 정리"), { model.startReviewNow() }))
        }
        if !model.conflictCopies.isEmpty {
            Banner(symbol: "exclamationmark.triangle.fill", text: L("충돌 사본 %d개: %@", model.conflictCopies.count, model.conflictCopies.joined(separator: ", ")), color: Theme.accent,
                   action: (L("폴더 열기"), { NSWorkspace.shared.open(model.folderURL) }))
        }
        if let sync = model.sync, sync.hasIssue {
            let retry: () -> Void = {
                if sync.status == .authExpired {
                    sync.connect()
                } else {
                    Task { @MainActor in _ = await sync.syncNow() }
                }
            }
            Banner(symbol: "exclamationmark.icloud.fill", text: sync.statusText, color: Theme.accent,
                   action: (sync.status == .authExpired ? L("다시 연결") : L("다시 시도"), retry))
        }
        if let error = model.errorMessage {
            Banner(symbol: "exclamationmark.circle.fill", text: error, color: Theme.accent, action: nil)
        }
    }

    // MARK: 받은편지함

    private var inboxSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) { showInbox.toggle() }
            } label: {
                HStack(spacing: 6) {
                    SectionLabel(text: L("받은편지함 %d", model.inbox.items.count), symbol: "tray.and.arrow.down", color: Theme.inbox)
                    Image(systemName: showInbox ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showInbox {
                ForEach(Array(TaskOrdering.sorted(model.inbox.items, due: \.dueDate).enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            CheckCircle(isOn: false, color: Theme.inbox, size: 18)
                            Text(item.text).font(.system(size: 13))
                            Spacer(minLength: 0)
                            if let due = item.dueDate { DueChip(due: due, today: model.today) }
                        }
                        HStack(spacing: 6) {
                            Button(L("오늘에 추가")) { model.processInbox(item, .addToday) }.buttonStyle(.pill(.primary))
                            Button(L("완료")) { model.processInbox(item, .markDone) }.buttonStyle(.pill)
                            Spacer()
                            Button(L("삭제")) { model.processInbox(item, .delete) }.buttonStyle(.pill(.ghost))
                        }
                        .controlSize(.small)
                    }
                    .card(padding: 10)
                }
            }
        }
    }
}

private struct SectionLabel: View {
    let text: String
    let symbol: String
    var color: Color = Theme.textSecondary

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(color)
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textSecondary)
        }
    }
}

private struct Banner: View {
    let symbol: String
    let text: String
    let color: Color
    let action: (String, () -> Void)?

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let action {
                Button(action.0, action: action.1).buttonStyle(.pill)
            }
        }
        .card(padding: 10, fill: color.opacity(0.12))
    }
}

/// 체크 목록. 미완료가 위, 완료는 접을 수 있는 "완료됨" 묶음으로.
private struct TaskSection: View {
    let model: AppModel
    let date: JournalDate
    let document: DayDocument
    @Binding var showCompleted: Bool
    let onToggleCompleted: () -> Void
    @State private var editingID: UUID?
    @State private var editText = ""
    @State private var hoveredID: UUID?
    /// 달력을 펼쳐 마감 날짜를 고르는 중인 항목.
    @State private var pickingDueID: UUID?

    var body: some View {
        let entries = document.taskEntries
        // 마감 없는 일(ASAP)이 먼저 적은 순서대로, 그다음 마감이 가까운 순서.
        let open = TaskOrdering.sorted(entries.filter { !$0.item.isDone }) { $0.item.dueDate }
        let done = entries.filter { $0.item.isDone }
        VStack(alignment: .leading, spacing: 6) {
            if entries.isEmpty {
                Text(L("할 일이 없어요. 위에서 추가해 보세요."))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else if open.isEmpty {
                Label(L("모두 끝냈어요!"), systemImage: "party.popper")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.success)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            ForEach(open) { row($0) }

            if !done.isEmpty {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { showCompleted.toggle() }
                    onToggleCompleted()
                } label: {
                    HStack(spacing: 6) {
                        Text(L("완료됨 %d", done.count)).font(.system(size: 12, weight: .semibold))
                        Image(systemName: showCompleted ? "chevron.down" : "chevron.right").font(.system(size: 10, weight: .bold))
                        Spacer()
                    }
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showCompleted { ForEach(done) { row($0) } }
            }
        }
    }

    /// 한 줄 + (마감 날짜를 고르는 중이면) 그 아래 펼친 달력.
    private func row(_ entry: DayDocument.Entry) -> some View {
        VStack(spacing: 6) {
            rowContent(entry)
            if pickingDueID == entry.id {
                DuePicker(
                    due: Binding(get: { entry.item.dueDate }, set: { model.setDueDate(entry, to: $0, on: date) }),
                    today: model.today,
                    onDone: { pickingDueID = nil }
                )
                .card(padding: 10)
            }
        }
    }

    private func rowContent(_ entry: DayDocument.Entry) -> some View {
        let item = entry.item
        return HStack(alignment: .center, spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { model.toggleDone(entry, on: date) }
            } label: {
                CheckCircle(isOn: item.isDone, color: item.isDone ? Theme.success : (item.isOverMigrated ? Theme.accent : Theme.textTertiary), size: 19)
            }
            .buttonStyle(.plain)

            if editingID == entry.id {
                TextField("", text: $editText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .onSubmit {
                        model.editText(entry, to: editText, on: date)
                        editingID = nil
                    }
                    .onExitCommand { editingID = nil }
            } else {
                Text(item.text)
                    .font(.system(size: 13))
                    .strikethrough(item.isDone, color: Theme.textTertiary)
                    .foregroundStyle(item.isDone ? Theme.textSecondary : (item.isOverMigrated ? Theme.accent : Theme.text))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        editText = item.text
                        editingID = entry.id
                    }
                    .contextMenu {
                        Button(L("수정")) {
                            editText = item.text
                            editingID = entry.id
                        }
                        Menu(L("마감 날짜")) {
                            Button(L("오늘")) { model.setDueDate(entry, to: model.today, on: date) }
                            Button(L("내일")) { model.setDueDate(entry, to: model.today.adding(days: 1), on: date) }
                            Button(L("일주일 뒤")) { model.setDueDate(entry, to: model.today.adding(days: 7), on: date) }
                            Button(L("날짜 고르기…")) { pickingDueID = entry.id }
                            if item.dueDate != nil {
                                Divider()
                                Button(L("마감 없애기 (ASAP)")) { model.setDueDate(entry, to: nil, on: date) }
                            }
                        }
                        Divider()
                        Button(L("삭제"), role: .destructive) { model.delete(entry, on: date) }
                    }
            }
            if let due = item.dueDate, !item.isDone {
                DueChip(due: due, today: model.today)
                    .onTapGesture { pickingDueID = pickingDueID == entry.id ? nil : entry.id }
            }
            if item.carryCount > 0 {
                Chip(text: "↻\(item.carryCount)", color: item.isOverMigrated ? Theme.accent : Theme.textSecondary)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(hoveredID == entry.id ? Theme.cardHover : Theme.card)
                .shadow(color: .black.opacity(item.isDone ? 0 : 0.05), radius: 2, y: 1)
        )
        .opacity(item.isDone ? 0.7 : 1)
        .onHover { hoveredID = $0 ? entry.id : (hoveredID == entry.id ? nil : hoveredID) }
    }
}

/// 접힌 창의 한 줄: 작은 동그라미 + 한 줄로 자른 내용 + 옮김 횟수.
private struct CompactRow: View {
    let model: AppModel
    let entry: DayDocument.Entry
    let date: JournalDate

    var body: some View {
        let item = entry.item
        HStack(spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { model.toggleDone(entry, on: date) }
            } label: {
                CheckCircle(isOn: false, color: item.isOverMigrated ? Theme.accent : Theme.textTertiary, size: 17)
            }
            .buttonStyle(.plain)
            .help(L("완료"))
            Text(item.text)
                .font(.system(size: 13))
                .foregroundStyle(item.isOverMigrated ? Theme.accent : Theme.text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let due = item.dueDate {
                DueChip(due: due, today: model.today)
            }
            if item.carryCount > 0 {
                Chip(text: "↻\(item.carryCount)", color: item.isOverMigrated ? Theme.accent : Theme.textSecondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: FloatingPanelController.compactRowHeight)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.card)
                .shadow(color: .black.opacity(0.05), radius: 2, y: 1)
        )
    }
}
