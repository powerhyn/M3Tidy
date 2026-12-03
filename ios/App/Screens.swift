import AuthenticationServices
import BulletCore
import SwiftUI

// MARK: - 연결 화면

struct ConnectScreen: View {
    let model: AppModel
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    var body: some View {
        let connecting = model.status == .connecting
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: Theme.sectionGap) {
                AppBadge(size: 48)
                Text(L("불렛저널")).font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.text)
                Text(L("Dropbox에 연결하면 맥과 같은 오늘 목록을 보고, 체크하고, 받은편지함에 할 일을 넣을 수 있어요."))
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.text2)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                if let error = model.errorMessage {
                    Text(error).font(.system(size: 13)).foregroundStyle(Theme.warning).fixedSize(horizontal: false, vertical: true)
                }
                Spacer().frame(height: 4)
                Button {
                    Task { await model.connect(using: webAuthenticationSession) }
                } label: {
                    Text(connecting ? L("연결 중…") : L("Dropbox 연결"))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(Theme.accent.opacity(connecting ? 0.6 : 1)))
                }
                .buttonStyle(.plain)
                .disabled(connecting)
            }
            .padding(28)
            .frame(maxWidth: 360)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
            .padding(Theme.edge)
        }
    }
}

// MARK: - 오늘 화면

struct TodayScreen: View {
    let model: AppModel
    let onOpenSettings: () -> Void
    @State private var showDone = true

    var body: some View {
        let open = model.openEntries
        let done = model.doneEntries
        let inbox = model.inboxItems
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.rowGap) {
                header
                Spacer().frame(height: Theme.sectionGap - Theme.rowGap)
                stats(open: open.count, done: done.count, inbox: inbox.count)
                Spacer().frame(height: Theme.sectionGap - Theme.rowGap)
                AddField(today: model.today) { text, due in model.add(text, dueDate: due) }
                Spacer().frame(height: Theme.sectionGap - Theme.rowGap)

                if model.displayDate == nil {
                    note(model.loadedOnce ? L("아직 날짜 파일이 없어요. 맥에서 아침 정리를 하면 생겨요.") : L("불러오는 중이에요…"))
                } else if model.document.tasks.isEmpty {
                    note(L("할 일이 없어요."))
                } else if open.isEmpty {
                    note(L("모두 끝냈어요!"), color: Theme.success)
                }

                ForEach(open) { entry in
                    TaskRow(item: entry.item, today: model.today) { model.toggle(entry) }
                }

                if !done.isEmpty {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { showDone.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Text(L("완료됨 %d", done.count))
                            Image(systemName: showDone ? "chevron.down" : "chevron.right").font(.system(size: 10, weight: .bold))
                            Spacer()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text2)
                        .padding(.top, Theme.sectionGap - Theme.rowGap)
                        .padding(.bottom, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if showDone {
                        ForEach(done) { entry in
                            TaskRow(item: entry.item, today: model.today) { model.toggle(entry) }
                        }
                    }
                }

                if !inbox.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("받은편지함 %d", inbox.count)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.inbox)
                        Text(L("맥의 아침 정리 때 처리돼요")).font(.system(size: 12)).foregroundStyle(Theme.text2)
                    }
                    .padding(.top, Theme.sectionGap - Theme.rowGap)
                    .padding(.bottom, 2)
                    ForEach(Array(inbox.enumerated()), id: \.offset) { _, item in
                        InboxRow(item: item, today: model.today)
                    }
                }
            }
            // 언어를 바꾸면 목록을 새로 그린다.
            .id(model.language)
            .padding(Theme.edge)
        }
        .background(Theme.background)
        .refreshable { await model.syncNow() }
    }

    @ViewBuilder
    private var header: some View {
        HStack(spacing: 10) {
            AppBadge(size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.displayDate == nil ? L("할 일") : (model.isToday ? L("오늘") : L("정리 전")))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.text)
                if let date = model.displayDate {
                    Text(date.formatted(model.language.longDateFormat)).font(.system(size: 12)).foregroundStyle(Theme.text2)
                }
            }
            Spacer(minLength: 8)
            syncStatus
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 19))
                    .foregroundStyle(Theme.text2)
                    .frame(width: 40, height: 40)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("설정"))
        }
        if model.displayDate != nil && !model.isToday {
            Text(L("맥에서 아직 오늘 아침 정리를 안 했어요. 마지막 목록을 보여 줘요."))
                .font(.system(size: 12))
                .foregroundStyle(Theme.warning)
                .padding(.top, 2)
        }
    }

    private var syncStatus: some View {
        let (text, color): (String, Color) = {
            if model.status == .syncing { return (L("동기화 중…"), Theme.text2) }
            if let problem = model.problemText { return (problem, Theme.warning) }
            if model.lastSync != nil { return (L("동기화됨"), Theme.text3) }
            return ("", Theme.text3)
        }()
        return Text(text)
            .font(.system(size: 11))
            .foregroundStyle(color)
            .lineLimit(2)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 170, alignment: .trailing)
    }

    private func stats(open: Int, done: Int, inbox: Int) -> some View {
        HStack(spacing: 0) {
            stat("\(open)", L("남음"), Theme.accent)
            stat("\(done)", L("완료"), Theme.success)
            stat("\(inbox)", L("받은편지함"), inbox > 0 ? Theme.inbox : Theme.text3)
        }
        .padding(.vertical, Theme.cardPadding)
        .card()
    }

    private func stat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 20, weight: .semibold)).foregroundStyle(color).monospacedDigit()
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
    }

    private func note(_ text: String, color: Color = Theme.text2) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Theme.sectionGap)
    }
}

// MARK: - 추가 입력칸

private struct AddField: View {
    let today: JournalDate
    let onAdd: (String, JournalDate?) -> Void
    @State private var text = ""
    @State private var due: JournalDate?
    @State private var pickingDue = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text("+").font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.accent)
            TextField(L("받은편지함에 할 일 추가"), text: $text)
                .font(.system(size: 16))
                .foregroundStyle(Theme.text)
                .submitLabel(.done)
                .focused($focused)
                .onSubmit(submit)
            Button { pickingDue = true } label: {
                DueChip(due: due, today: today, emptyText: L("ASAP"))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("마감 날짜"))
            if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                Button(L("추가"), action: submit)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.vertical, 8)
            }
        }
        .padding(.horizontal, Theme.cardPadding)
        .frame(minHeight: 52)
        .card()
        .sheet(isPresented: $pickingDue) {
            DuePickerSheet(today: today, due: $due)
        }
    }

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onAdd(trimmed, due)
        text = ""
        due = nil
    }
}

/// 마감 날짜 고르기: 빠른 선택(오늘·내일·다음 주) + 달력 + 마감 없음.
private struct DuePickerSheet: View {
    let today: JournalDate
    @Binding var due: JournalDate?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.sectionGap) {
                    HStack(spacing: 8) {
                        quick(L("오늘"), today)
                        quick(L("내일"), today.adding(days: 1))
                        quick(L("다음 주"), today.adding(days: 7))
                    }
                    DatePicker(
                        L("마감 날짜"),
                        selection: Binding(
                            get: { (due ?? today).noon() },
                            set: { due = JournalDate(date: $0) }
                        ),
                        in: today.noon()...,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .padding(.horizontal, 8)
                    .card()
                    Button {
                        due = nil
                        dismiss()
                    } label: {
                        Text(L("마감 없음 (ASAP)"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(due == nil ? Theme.text3 : Theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .card()
                    }
                    .buttonStyle(.plain)
                }
                .padding(Theme.edge)
            }
            .background(Theme.background)
            .navigationTitle(L("마감 날짜"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("닫기")) { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func quick(_ label: String, _ date: JournalDate) -> some View {
        let selected = due == date
        return Button {
            due = date
            dismiss()
        } label: {
            Text(label)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(selected ? .white : Theme.text)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(selected ? Theme.accent : Theme.card))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 마감 표시

enum DueLabel {
    /// 오늘 / 내일 / D-N, 지난 것은 빨간 "N일 지남".
    static func describe(_ due: JournalDate, today: JournalDate) -> (text: String, color: Color, fill: Color) {
        let days = today.days(to: due)
        switch days {
        case ..<0: return (L("%d일 지남", -days), .white, Theme.accent)
        case 0: return (L("오늘"), Theme.accent, Theme.accentSoft)
        case 1: return (L("내일"), Theme.warning, Theme.chip)
        default: return (L("D-%d", days), Theme.text2, Theme.chip)
        }
    }
}

struct DueChip: View {
    let due: JournalDate?
    let today: JournalDate
    /// 마감이 없을 때 보여 줄 글(없으면 아무것도 안 보인다).
    var emptyText: String?

    var body: some View {
        if let due {
            let label = DueLabel.describe(due, today: today)
            Chip(text: label.text, color: label.color, fill: label.fill, symbol: "calendar")
        } else if let emptyText {
            Chip(text: emptyText, color: Theme.text3, symbol: "calendar")
        }
    }
}

// MARK: - 줄

private struct TaskRow: View {
    let item: TaskItem
    let today: JournalDate
    let onToggle: () -> Void

    var body: some View {
        let red = item.isOverMigrated && !item.isDone
        Button(action: onToggle) {
            HStack(spacing: 10) {
                CheckCircle(isOn: item.isDone, color: item.isDone ? Theme.success : (red ? Theme.accent : Theme.text3))
                Text(item.text)
                    .font(.system(size: 15))
                    .foregroundStyle(item.isDone ? Theme.text2 : (red ? Theme.accent : Theme.text))
                    .strikethrough(item.isDone, color: Theme.text3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
                if !item.isDone { DueChip(due: item.dueDate, today: today) }
                if item.carryCount > 0 {
                    Chip(text: "↻\(item.carryCount)", color: red ? Theme.accent : Theme.text2, fill: red ? Theme.accentSoft : Theme.chip)
                }
            }
            .padding(.horizontal, Theme.cardPadding)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(item.isDone ? [.isSelected] : [])
    }
}

private struct InboxRow: View {
    let item: InboxItem
    let today: JournalDate

    var body: some View {
        HStack(spacing: 10) {
            CheckCircle(isOn: false, color: Theme.inbox, size: 18)
            Text(item.text)
                .font(.system(size: 14))
                .foregroundStyle(Theme.text)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            DueChip(due: item.dueDate, today: today)
        }
        .padding(.horizontal, Theme.cardPadding)
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .card()
    }
}

// MARK: - 설정 화면

struct SettingsScreen: View {
    @Bindable var model: AppModel
    @State private var confirming = false

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.sectionGap) {
                sectionTitle(L("일반"))
                VStack(spacing: 0) {
                    pickerRow(L("언어")) {
                        Picker(L("언어"), selection: $model.language) {
                            ForEach(AppLanguage.allCases) { Text($0.displayName).tag($0) }
                        }
                    }
                    divider
                    pickerRow(L("하루 시작 시각")) {
                        Picker(L("하루 시작 시각"), selection: Binding(
                            get: { model.dayStartHour },
                            set: { model.setDayStartHour($0) }
                        )) {
                            ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
                        }
                    }
                }
                .padding(.horizontal, Theme.cardPadding)
                .card()
                footnote(L("이 시각에 새 날이 시작돼요. 맥·폰이 Dropbox로 함께 써요."))

                sectionTitle("Dropbox")
                VStack(spacing: 0) {
                    infoRow(L("상태"), model.hasProblem ? L("문제 있음") : L("연결됨"), model.hasProblem ? Theme.warning : Theme.success)
                    divider
                    infoRow(L("폴더"), "Apps/M3BulletJournal/\(DropboxConfig.rootFolder)")
                    divider
                    infoRow(L("마지막 동기화"), model.lastSync.map(Self.format) ?? L("아직 없음"))
                    if let problem = model.problemText {
                        divider
                        Text(problem)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.warning)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                    }
                    divider
                    actionRow(model.status == .syncing ? L("동기화 중…") : L("지금 동기화"), enabled: model.status != .syncing) {
                        Task { await model.syncNow() }
                    }
                }
                .padding(.horizontal, Theme.cardPadding)
                .card()

                sectionTitle(L("앱 정보"))
                infoRow(L("버전"), version)
                    .padding(.horizontal, Theme.cardPadding)
                    .card()

                Spacer().frame(height: 24)
                actionRow(L("Dropbox 연결 해제")) { confirming = true }
                    .padding(.horizontal, Theme.cardPadding)
                    .card()
                footnote(L("이 폰에서만 연결을 끊어요. Dropbox의 파일과 맥 앱은 그대로예요."))
            }
            .padding(Theme.edge)
        }
        .background(Theme.background)
        .navigationTitle(L("설정"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(L("Dropbox 연결을 해제할까요?"), isPresented: $confirming) {
            Button(L("연결 해제"), role: .destructive) { model.disconnect() }
            Button(L("취소"), role: .cancel) {}
        } message: {
            Text(L("다시 쓰려면 Dropbox에 다시 로그인해야 해요.") + (model.hasUnsentChanges ? "\n\n" + L("아직 보내지 못한 변경은 사라져요.") : ""))
        }
    }

    private static func format(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Loc.current.locale
        f.dateFormat = Loc.current.dateTimeFormat
        return f.string(from: date)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.text2)
            .padding(.leading, 4)
            .padding(.top, 4)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(Theme.text3)
            .padding(.horizontal, 4)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var divider: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }

    private func infoRow(_ label: String, _ value: String, _ color: Color = Theme.text) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.text2)
            Spacer(minLength: 12)
            Text(value).foregroundStyle(color).multilineTextAlignment(.trailing)
        }
        .font(.system(size: 15))
        .frame(minHeight: 48)
    }

    private func pickerRow<P: View>(_ label: String, @ViewBuilder picker: () -> P) -> some View {
        HStack {
            Text(label).font(.system(size: 15)).foregroundStyle(Theme.text2)
            Spacer(minLength: 12)
            picker().pickerStyle(.menu).labelsHidden()
        }
        .frame(minHeight: 48)
    }

    private func actionRow(_ text: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? Theme.accent : Theme.text3)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
