import SwiftUI
import BulletCore

/// 아침 정리 화면(메인 모니터). 사이드바 · 목록 · 상세의 3단 구성.
/// 화면이 screenSaver 레벨이라 팝업 메뉴는 쓰지 않는다.
struct ReviewView: View {
    @Bindable var model: ReviewModel
    @State private var scrollTarget: Bucket?

    enum Bucket: String, CaseIterable, Identifiable {
        case carried, scheduled, inbox
        var id: String { rawValue }

        var title: String {
            switch self {
            case .carried: L("못 끝낸 일")
            case .scheduled: L("예정된 일")
            case .inbox: L("받은편지함")
            }
        }

        var symbol: String {
            switch self {
            case .carried: "arrow.uturn.forward"
            case .scheduled: "calendar"
            case .inbox: "tray.and.arrow.down"
            }
        }

        var color: Color {
            switch self {
            case .carried: Theme.carried
            case .scheduled: Theme.scheduled
            case .inbox: Theme.inbox
            }
        }

        func contains(_ source: ReviewSource) -> Bool {
            switch (self, source) {
            case (.carried, .carried), (.scheduled, .scheduled), (.inbox, .inbox): true
            default: false
            }
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(model: model, scrollTarget: $scrollTarget)
                .frame(width: 250)
            Divider().overlay(Theme.line)
            CenterColumn(model: model, scrollTarget: $scrollTarget)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            DetailColumn(model: model)
                .frame(width: 420)
                .frame(maxHeight: .infinity)
                .background(Theme.sidebar)
                .overlay(alignment: .leading) { Rectangle().fill(Theme.line).frame(width: 1) }
        }
        .background(Theme.background)
        .foregroundStyle(Theme.text)
    }
}

// MARK: - 사이드바

private struct Sidebar: View {
    let model: ReviewModel
    @Binding var scrollTarget: ReviewView.Bucket?

    private var total: Int { model.candidates.count }
    private var done: Int { total - model.session.undecidedCount }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AppBadge(size: 30)
                Text(L("불렛저널")).font(.system(size: 17, weight: .bold))
            }
            .padding(.bottom, 32)

            Text(L("좋은 아침이에요")).font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
            Text(model.today.longLabel).font(.system(size: 22, weight: .bold)).padding(.top, 2)

            HStack(spacing: 14) {
                ZStack {
                    ProgressRing(progress: total == 0 ? 1 : Double(done) / Double(total), size: 58, lineWidth: 6)
                    Text(total == 0 ? "✓" : "\(done)/\(total)")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.session.canStartDay ? L("정리 완료") : L("정리 중"))
                        .font(.system(size: 14, weight: .semibold))
                    Text(model.session.canStartDay ? L("오늘을 시작할 수 있어요") : L("남은 항목 %d개", model.session.undecidedCount))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.vertical, 24)

            VStack(spacing: 2) {
                ForEach(ReviewView.Bucket.allCases) { group in
                    let items = model.candidates.filter { group.contains($0.source) }
                    let left = items.filter { model.decision($0.id) == nil }.count
                    Button {
                        scrollTarget = group
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: group.symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(group.color)
                                .frame(width: 20)
                            Text(group.title).font(.system(size: 14))
                            Spacer()
                            if left > 0 {
                                Text("\(left)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            } else if !items.isEmpty {
                                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.success)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(items.isEmpty ? 0.45 : 1)
                }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                Text(L("오늘로 옮기려면 원문을 보고 직접 다시 적어야 해요. 다시 적을 가치가 없는 일이라면 지우세요."))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if model.canSnooze {
                    Button {
                        model.snooze()
                    } label: {
                        Label(L("급한 일이 있어요 · 1시간 뒤 다시"), systemImage: "clock.arrow.circlepath")
                    }
                    .buttonStyle(.pill(.ghost))
                    .padding(.leading, -12)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 40)
        .padding(.bottom, 24)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.sidebar)
    }
}

// MARK: - 가운데: 통계 + 정리 대상

private struct CenterColumn: View {
    let model: ReviewModel
    @Binding var scrollTarget: ReviewView.Bucket?

    var body: some View {
        VStack(spacing: 0) {
            stats
                .padding(.horizontal, 32)
                .padding(.top, 40)
                .padding(.bottom, 24)

            if model.offline {
                Label(L("오프라인이에요. 폰에서 넣은 항목이 빠졌을 수 있어요."), systemImage: "wifi.slash")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: 12, fill: Theme.warning.opacity(0.12))
                    .padding(.horizontal, 32)
                    .padding(.bottom, 16)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if model.candidates.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "sun.max.fill").font(.system(size: 40)).foregroundStyle(Theme.warning)
                                Text(L("정리할 일이 없어요")).font(.system(size: 17, weight: .semibold))
                                Text(L("오른쪽에 오늘 할 일을 적고 시작해요.")).foregroundStyle(Theme.textSecondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80)
                        }
                        ForEach(ReviewView.Bucket.allCases) { group in
                            let items = model.candidates.filter { group.contains($0.source) }
                            if !items.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    SectionHeader(group: group, items: items)
                                    ForEach(items) { CandidateCard(model: model, candidate: $0) }
                                }
                                .id(group)
                            }
                        }
                    }
                    .padding(.horizontal, 32)
                    .padding(.bottom, 24)
                }
                .onChange(of: scrollTarget) {
                    guard let target = scrollTarget else { return }
                    withAnimation { proxy.scrollTo(target, anchor: .top) }
                    scrollTarget = nil
                }
            }

            footer
        }
    }

    private var stats: some View {
        let over = model.candidates.filter(\.isOverMigrated).count
        let todayCount = model.existingToday.count + model.plannedToday.count + model.session.newItems.count
        return HStack(spacing: 0) {
            StatTile(value: "\(model.candidates.count)", label: L("정리할 항목"))
            divider
            StatTile(value: "\(model.session.undecidedCount)", label: L("남은 항목"))
            divider
            StatTile(value: "\(over)", label: L("3번 넘게 옮긴 일"), color: over > 0 ? Theme.accent : Theme.textTertiary)
            divider
            StatTile(value: "\(todayCount)", label: L("오늘 할 일"), color: Theme.success)
        }
        .padding(.vertical, 4)
        .card(padding: 16)
    }

    private var divider: some View {
        Rectangle().fill(Theme.line).frame(width: 1, height: 36)
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .foregroundStyle(Theme.accent)
                    .font(.system(size: 13))
            } else {
                Text(model.session.canStartDay ? L("모두 정리했어요. 좋은 하루 보내세요!") : L("모든 항목을 정리하면 시작할 수 있어요."))
                    .font(.system(size: 13))
                    .foregroundStyle(model.session.canStartDay ? Theme.success : Theme.textSecondary)
            }
            Spacer()
            Button {
                model.start()
            } label: {
                HStack(spacing: 8) {
                    Text(L("오늘 시작"))
                    Image(systemName: "arrow.right")
                }
            }
            .buttonStyle(.pill(.primary, large: true))
            .disabled(!model.session.canStartDay)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 16)
        .background(Theme.background)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

private struct SectionHeader: View {
    let group: ReviewView.Bucket
    let items: [ReviewCandidate]

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: group.symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(group.color)
            Text(title).font(.system(size: 14, weight: .semibold))
            Text("\(items.count)").font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
        }
        .padding(.leading, 4)
    }

    private var title: String {
        if group == .carried, case .carried(let date) = items.first?.source {
            return "\(group.title) · \(date.shortLabel)"
        }
        return group.title
    }
}

// MARK: - 항목 카드

private struct CandidateCard: View {
    let model: ReviewModel
    let candidate: ReviewCandidate

    private var decision: ReviewDecision? { model.decision(candidate.id) }
    private var isRed: Bool { candidate.isOverMigrated && decision == nil }
    private var isActive: Bool {
        switch model.mode {
        case .migrate(let id), .postpone(let id), .split(let id): id == candidate.id
        case .overview: false
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            statusIcon
            VStack(alignment: .leading, spacing: 4) {
                Text(candidate.text)
                    .font(.system(size: 15, weight: decision == nil ? .medium : .regular))
                    .foregroundStyle(decision == nil ? (isRed ? Theme.accent : Theme.text) : Theme.textSecondary)
                    .strikethrough(decision == .drop, color: Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    if candidate.carryCount > 0 {
                        Chip(text: L("%d번 옮김", candidate.carryCount), color: candidate.isOverMigrated ? Theme.accent : Theme.textSecondary, symbol: "arrow.uturn.forward")
                    }
                    if case .scheduled(let date) = candidate.source {
                        Chip(text: date.shortLabel, color: Theme.scheduled, symbol: "calendar")
                    }
                    if let due = candidate.dueDate {
                        DueChip(due: due, today: model.today)
                    }
                    if let decision {
                        Text(summary(decision)).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                    } else if isRed {
                        Text(L("쪼개거나, 지우거나, 날짜를 정해 보세요")).font(.system(size: 12)).foregroundStyle(Theme.accent)
                    }
                }
            }
            Spacer(minLength: 12)
            buttons
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .fill(isActive ? Theme.accentSoft : (isRed ? Theme.redCard : Theme.card))
                .shadow(color: .black.opacity(decision == nil ? 0.06 : 0.02), radius: 3, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(isActive ? Theme.accent.opacity(0.55) : (isRed ? Theme.accentLine : .clear), lineWidth: 1.5)
        )
        .opacity(decision == nil ? 1 : 0.7)
    }

    private var groupColor: Color {
        switch candidate.source {
        case .carried: Theme.carried
        case .scheduled: Theme.scheduled
        case .inbox: Theme.inbox
        }
    }

    private var statusIcon: some View {
        let (on, symbol, color): (Bool, String, Color) = {
            switch decision {
            case nil: (false, "", isRed ? Theme.accent : groupColor)
            case .migrate: (true, "arrow.right", Theme.accent)
            case .postpone: (true, "calendar", Theme.scheduled)
            case .split: (true, "scissors", Theme.carried)
            case .addToday: (true, "plus", Theme.inbox)
            case .markDone: (true, "checkmark", Theme.success)
            case .drop: (true, "xmark", Theme.textTertiary)
            }
        }()
        return CheckCircle(isOn: on, color: color, symbol: symbol, size: 22)
    }

    @ViewBuilder
    private var buttons: some View {
        if decision != nil {
            Button(L("되돌리기")) { model.undo(candidate.id) }
                .buttonStyle(.pill(.ghost))
        } else if candidate.source.isMigration {
            HStack(spacing: 6) {
                Button(L("오늘로 옮기기")) { model.mode = .migrate(candidate.id) }
                    .buttonStyle(.pill(.primary))
                Button(L("미루기")) { model.mode = .postpone(candidate.id) }
                    .buttonStyle(.pill)
                Button(L("쪼개기")) { model.mode = .split(candidate.id) }
                    .buttonStyle(.pill)
                Button(L("지우기")) { model.decide(candidate.id, .drop) }
                    .buttonStyle(.pill(.ghost))
            }
        } else {
            HStack(spacing: 6) {
                Button(L("오늘에 추가")) { model.decide(candidate.id, .addToday) }
                    .buttonStyle(.pill(.primary))
                Button(L("완료")) { model.decide(candidate.id, .markDone) }
                    .buttonStyle(.pill)
                Button(L("삭제")) { model.decide(candidate.id, .drop) }
                    .buttonStyle(.pill(.ghost))
            }
        }
    }

    private func summary(_ decision: ReviewDecision) -> String {
        switch decision {
        case .migrate(let text): text == candidate.text ? L("오늘로 옮김") : L("오늘로 옮김 · %@", text)
        case .postpone(let date): L("%@로 미룸", date.shortLabel)
        case .split(let parts): L("쪼갬 · %@", parts.joined(separator: " / "))
        case .addToday: L("오늘에 추가함")
        case .markDone: L("완료로 기록함")
        case .drop: candidate.source.isMigration ? L("지움") : L("삭제함")
        }
    }
}

// MARK: - 오른쪽: 상세

private struct DetailColumn: View {
    let model: ReviewModel

    var body: some View {
        Group {
            switch model.mode {
            case .overview: TodayPanel(model: model)
            case .migrate(let id): MigratePanel(model: model, id: id).id(id)
            case .postpone(let id): PostponePanel(model: model, id: id).id(id)
            case .split(let id): SplitPanel(model: model, id: id).id(id)
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 40)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct PanelHeader: View {
    let title: String
    var subtitle: String?
    var symbol: String
    var color: Color = Theme.accent

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(color.opacity(0.14))
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 19, weight: .bold))
                if let subtitle {
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .padding(.bottom, 4)
    }
}

private struct PanelButtons: View {
    let confirm: String
    var enabled = true
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        HStack {
            Button(L("취소"), action: onCancel).buttonStyle(.pill)
            Spacer()
            Button(confirm, action: onConfirm)
                .buttonStyle(.pill(.primary))
                .disabled(!enabled)
        }
        .padding(.top, 4)
    }
}

/// 기본: 오늘 목록 미리보기 + 새 일 추가.
private struct TodayPanel: View {
    let model: ReviewModel
    @State private var newText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHeader(title: L("오늘 할 일"), subtitle: model.today.longLabel, symbol: "sun.max.fill", color: Theme.warning)

            DueAddField(placeholder: L("오늘 새로 생각난 일 추가"), text: $newText, today: model.today) { text, due in
                model.addNew(text, dueDate: due)
                newText = ""
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(model.existingToday.enumerated()), id: \.offset) { _, item in
                        row(item.text, done: item.isDone, carry: item.carryCount, due: item.dueDate, note: L("미리 적음"), onRemove: nil)
                    }
                    ForEach(Array(model.plannedToday.enumerated()), id: \.offset) { _, item in
                        row(item.text, done: item.isDone, carry: item.carry, due: item.due, note: nil, onRemove: nil)
                    }
                    ForEach(Array(model.session.newItems.enumerated()), id: \.offset) { index, item in
                        row(item.text, done: false, carry: 0, due: item.dueDate, note: L("새로 추가"), onRemove: { model.removeNew(at: index) })
                    }
                    if model.existingToday.isEmpty && model.plannedToday.isEmpty && model.session.newItems.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "list.bullet.clipboard").font(.system(size: 28)).foregroundStyle(Theme.textTertiary)
                            Text(L("왼쪽 항목을 옮기거나 새로 적으면 여기에 쌓여요."))
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 32)
                    }
                }
            }
        }
    }

    private func row(_ text: String, done: Bool, carry: Int, due: JournalDate?, note: String?, onRemove: (() -> Void)?) -> some View {
        HStack(spacing: 10) {
            CheckCircle(isOn: done, color: done ? Theme.success : Theme.textTertiary, size: 18)
            Text(text)
                .font(.system(size: 14))
                .strikethrough(done, color: Theme.textTertiary)
                .foregroundStyle(done ? Theme.textSecondary : Theme.text)
            Spacer(minLength: 4)
            if let due, !done { DueChip(due: due, today: model.today) }
            if carry > 0 { Chip(text: "↻\(carry)", color: carry >= 3 ? Theme.accent : Theme.textSecondary) }
            if let note { Text(note).font(.system(size: 11)).foregroundStyle(Theme.textTertiary) }
            if let onRemove {
                IconButton(symbol: "xmark", help: L("빼기"), color: Theme.textTertiary, action: onRemove)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.card))
    }
}

/// 오늘로 옮기기: 1단계 베껴 쓰기 → 2단계 다듬기(선택).
private struct MigratePanel: View {
    let model: ReviewModel
    let id: Int

    var body: some View {
        if let candidate = model.candidate(id) {
            let passed = model.canMigrate(id)
            let ratio = model.ratio(id)
            VStack(alignment: .leading, spacing: 12) {
                PanelHeader(title: L("오늘로 옮기기"), subtitle: passed ? L("2단계 · 필요하면 다듬기") : L("1단계 · 원문을 보고 다시 적기"), symbol: "arrow.right")

                VStack(alignment: .leading, spacing: 6) {
                    Text(L("원문")).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                    Text(candidate.text)
                        .font(.system(size: 18, weight: .medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card(padding: 12, fill: Theme.background)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L("직접 다시 적기")).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                    NoPasteTextField(
                        text: Binding(get: { model.typedText(id) }, set: { model.setTyped(id, $0) }),
                        placeholder: L("위 문장을 보면서 적어 주세요"),
                        onSubmit: { model.migrate(id) }
                    )
                    .frame(minHeight: 44)
                    .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.line)
                            Capsule()
                                .fill(passed ? Theme.successDecor : Theme.accentDecor)
                                .frame(width: geo.size.width * (passed ? 1 : min(1, ratio / model.threshold)))
                                .animation(.easeOut(duration: 0.15), value: ratio)
                        }
                    }
                    .frame(height: 6)
                    if passed {
                        Label(L("통과했어요. 자유롭게 다듬은 뒤 옮기세요."), systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.success)
                    } else {
                        Text(L("원문과 %d%% 일치 · %d%% 이상이면 통과", Int(ratio * 100), Int(model.threshold * 100)))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Label(L("붙여넣기는 막혀 있어요"), systemImage: "doc.on.clipboard")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                }

                PanelButtons(confirm: L("옮기기  ⏎"), enabled: passed, onCancel: { model.mode = .overview }, onConfirm: { model.migrate(id) })
            }
        }
    }
}

private struct PostponePanel: View {
    let model: ReviewModel
    let id: Int
    @State private var date: Date

    init(model: ReviewModel, id: Int) {
        self.model = model
        self.id = id
        _date = State(initialValue: model.today.adding(days: 1).noon())
    }

    var body: some View {
        if let candidate = model.candidate(id) {
            let tomorrow = model.today.adding(days: 1)
            VStack(alignment: .leading, spacing: 12) {
                PanelHeader(title: L("미루기"), subtitle: L("그날 아침 정리에 다시 나와요"), symbol: "calendar", color: Theme.scheduled)
                Text(candidate.text)
                    .font(.system(size: 16, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: 12, fill: Theme.background)
                HStack(spacing: 6) {
                    quick(L("내일"), tomorrow)
                    quick(L("모레"), model.today.adding(days: 2))
                    quick(L("일주일 뒤"), model.today.adding(days: 7))
                }
                MonthCalendar(
                    selection: Binding(get: { JournalDate(date: date) }, set: { date = $0.noon() }),
                    minimum: tomorrow,
                    today: model.today
                )
                .card(padding: 12)
                Label(JournalDate(date: date).longLabel, systemImage: "calendar")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.scheduled)
                PanelButtons(confirm: L("미루기"), onCancel: { model.mode = .overview }, onConfirm: {
                    model.decide(id, .postpone(to: JournalDate(date: date)))
                })
            }
        }
    }

    private func quick(_ title: String, _ target: JournalDate) -> some View {
        let selected = JournalDate(date: date) == target
        return Button(title) { date = target.noon() }
            .buttonStyle(.pill(selected ? .primary : .secondary))
    }
}

private struct SplitPanel: View {
    let model: ReviewModel
    let id: Int
    @State private var parts: [String] = ["", ""]

    var body: some View {
        if let candidate = model.candidate(id) {
            VStack(alignment: .leading, spacing: 12) {
                PanelHeader(title: L("쪼개기"), subtitle: L("바로 손댈 수 있는 작은 일로"), symbol: "scissors", color: Theme.carried)
                Text(candidate.text)
                    .font(.system(size: 16, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: 12, fill: Theme.background)
                Text(L("나눈 일은 각각 새 일로 오늘에 들어가요."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                VStack(spacing: 8) {
                    ForEach(parts.indices, id: \.self) { index in
                        HStack(spacing: 10) {
                            CheckCircle(isOn: false, color: Theme.textTertiary, size: 18)
                            TextField(L("작은 일 %d", index + 1), text: $parts[index])
                                .textFieldStyle(.plain)
                                .font(.system(size: 14))
                            if parts.count > 1 {
                                IconButton(symbol: "minus.circle", help: L("빼기"), color: Theme.textTertiary) { parts.remove(at: index) }
                            }
                        }
                        .card(padding: 10)
                    }
                }
                Button {
                    parts.append("")
                } label: {
                    Label(L("한 줄 더"), systemImage: "plus")
                }
                .buttonStyle(.pill(.ghost))
                PanelButtons(confirm: L("쪼개기"), onCancel: { model.mode = .overview }, onConfirm: {
                    model.decide(id, .split(parts.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }))
                })
            }
        }
    }
}
