import SwiftUI
import BulletCore

/// 아침 정리 화면(메인 모니터). 화면이 screenSaver 레벨이라 팝업 메뉴는 쓰지 않는다.
struct ReviewView: View {
    @Bindable var model: ReviewModel

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.offline {
                Label("오프라인: 폰에서 넣은 항목이 빠졌을 수 있어요.", systemImage: "wifi.slash")
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(Color.orange.opacity(0.15))
            }
            HStack(alignment: .top, spacing: 28) {
                candidateList
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                rightPanel
                    .frame(width: 440, alignment: .top)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 24)
            Divider()
            footer
        }
        .frame(maxWidth: 1280, maxHeight: .infinity)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 머리말

    private var header: some View {
        VStack(spacing: 6) {
            Text("좋은 아침이에요 · \(model.today.longLabel)")
                .font(.largeTitle.bold())
            Text("못 끝낸 일을 하나씩 정리해 주세요. 오늘로 옮기려면 직접 다시 적어야 해요.")
                .foregroundStyle(.secondary)
        }
        .padding(.top, 48)
        .padding(.bottom, 16)
    }

    // MARK: 왼쪽: 정리 대상

    private var candidateList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if model.candidates.isEmpty {
                    Text("정리할 항목이 없어요. 오늘 할 일을 적고 시작해요.")
                        .foregroundStyle(.secondary)
                        .padding(.top, 20)
                }
                ForEach(model.candidates) { candidate in
                    CandidateRow(model: model, candidate: candidate)
                }
            }
            .padding(.bottom, 20)
        }
    }

    // MARK: 오른쪽

    @ViewBuilder
    private var rightPanel: some View {
        switch model.mode {
        case .overview: TodayPanel(model: model)
        case .migrate(let id): MigratePanel(model: model, id: id).id(id)
        case .postpone(let id): PostponePanel(model: model, id: id).id(id)
        case .split(let id): SplitPanel(model: model, id: id).id(id)
        }
    }

    // MARK: 아래

    private var footer: some View {
        HStack(spacing: 16) {
            let left = model.session.undecidedCount
            Text(left == 0 ? "모두 정리했어요." : "남은 항목 \(left)개")
                .font(.headline)
                .foregroundStyle(left == 0 ? .green : .secondary)
            if let error = model.errorMessage {
                Text(error).foregroundStyle(.red)
            }
            Spacer()
            if model.canSnooze {
                Button("급한 일이 있어요 · 1시간 뒤 다시") { model.snooze() }
                    .buttonStyle(.link)
            }
            Button {
                model.start()
            } label: {
                Text("오늘 시작").font(.title3.bold()).padding(.horizontal, 24).padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!model.session.canStartDay)
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 20)
    }
}

// MARK: - 항목 한 줄

private struct CandidateRow: View {
    let model: ReviewModel
    let candidate: ReviewCandidate

    private var decision: ReviewDecision? { model.decision(candidate.id) }
    private var isActive: Bool {
        switch model.mode {
        case .migrate(let id), .postpone(let id), .split(let id): id == candidate.id
        case .overview: false
        }
    }
    private var isRed: Bool { candidate.isOverMigrated && decision == nil }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    SourceBadge(source: candidate.source)
                    if candidate.carryCount > 0 {
                        Text("↻\(candidate.carryCount)")
                            .font(.caption.bold())
                            .foregroundStyle(candidate.isOverMigrated ? .red : .secondary)
                    }
                }
                Text(candidate.text)
                    .font(.title3)
                    .foregroundStyle(isRed ? .red : (decision == nil ? .primary : .secondary))
                    .strikethrough(decision == .drop)
                if isRed {
                    Text("3번 넘게 옮긴 일이에요. 쪼개거나, 지우거나, 날짜를 정해 보세요.")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
                if let decision {
                    Text(summary(decision))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            buttons
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isActive ? Color.accentColor.opacity(0.10) : Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isRed ? Color.red.opacity(0.6) : Color.clear, lineWidth: 1.5)
        )
        .opacity(decision == nil ? 1 : 0.75)
    }

    @ViewBuilder
    private var buttons: some View {
        if decision != nil {
            Button("되돌리기") { model.undo(candidate.id) }
        } else if candidate.source.isMigration {
            HStack(spacing: 6) {
                Button("오늘로 옮기기") { model.mode = .migrate(candidate.id) }
                    .buttonStyle(.borderedProminent)
                Button("미루기") { model.mode = .postpone(candidate.id) }
                Button("쪼개기") { model.mode = .split(candidate.id) }
                Button("지우기") { model.decide(candidate.id, .drop) }
            }
        } else {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    Button("오늘에 추가") { model.decide(candidate.id, .addToday) }
                        .buttonStyle(.borderedProminent)
                    Button("완료") { model.decide(candidate.id, .markDone) }
                }
                Button("삭제") { model.decide(candidate.id, .drop) }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
    }

    private func summary(_ decision: ReviewDecision) -> String {
        switch decision {
        case .migrate(let text): "→ 오늘: \(text)"
        case .postpone(let date): "→ \(date.shortLabel)로 미룸"
        case .split(let parts): "→ 쪼갬: \(parts.joined(separator: " / "))"
        case .addToday: "→ 오늘에 추가"
        case .markDone: "→ 완료로 기록"
        case .drop: candidate.source.isMigration ? "지움" : "삭제함"
        }
    }
}

private struct SourceBadge: View {
    let source: ReviewSource

    var body: some View {
        Text(label)
            .font(.caption.bold())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.15)))
            .foregroundStyle(color)
    }

    private var label: String {
        switch source {
        case .carried(let date): "\(date.shortLabel)에서"
        case .scheduled(let date): "예정 \(date.shortLabel)"
        case .inbox: "받은편지함"
        }
    }

    private var color: Color {
        switch source {
        case .carried: .blue
        case .scheduled: .purple
        case .inbox: .teal
        }
    }
}

// MARK: - 오른쪽 패널들

private struct PanelTitle: View {
    let text: String
    var body: some View { Text(text).font(.title2.bold()).padding(.bottom, 4) }
}

/// 기본: 오늘 목록 미리보기 + 새 일 추가.
private struct TodayPanel: View {
    let model: ReviewModel
    @State private var newText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelTitle(text: "오늘 할 일")
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(model.existingToday.enumerated()), id: \.offset) { _, item in
                        line(item.text, done: item.isDone, carry: item.carryCount, note: "이미 적음")
                    }
                    ForEach(Array(model.plannedToday.enumerated()), id: \.offset) { _, item in
                        line(item.text, done: item.isDone, carry: item.carry, note: nil)
                    }
                    ForEach(Array(model.session.newItems.enumerated()), id: \.offset) { index, text in
                        HStack {
                            line(text, done: false, carry: 0, note: "새로 추가")
                            Button {
                                model.removeNew(at: index)
                            } label: { Image(systemName: "xmark.circle.fill") }
                                .buttonStyle(.borderless)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if model.existingToday.isEmpty && model.plannedToday.isEmpty && model.session.newItems.isEmpty {
                        Text("아직 비어 있어요.").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 420)
            Divider()
            Text("오늘 새로 생각난 일").font(.headline)
            TextField("적고 Enter", text: $newText)
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .onSubmit {
                    model.addNew(newText)
                    newText = ""
                }
        }
    }

    private func line(_ text: String, done: Bool, carry: Int, note: String?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.square" : "square").foregroundStyle(.secondary)
            Text(text).strikethrough(done)
            if carry > 0 { Text("↻\(carry)").font(.caption).foregroundStyle(.secondary) }
            if let note { Text(note).font(.caption).foregroundStyle(.tertiary) }
        }
    }
}

/// 오늘로 옮기기: 1단계 베껴 쓰기 → 2단계 다듬기(선택).
private struct MigratePanel: View {
    let model: ReviewModel
    let id: Int

    var body: some View {
        if let candidate = model.candidate(id) {
            let passed = model.canMigrate(id)
            VStack(alignment: .leading, spacing: 14) {
                PanelTitle(text: "오늘로 옮기기")
                Text("원문").font(.caption).foregroundStyle(.secondary)
                Text(candidate.text)
                    .font(.title2)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor)))
                Text("직접 다시 적기").font(.caption).foregroundStyle(.secondary)
                NoPasteTextField(
                    text: Binding(get: { model.typedText(id) }, set: { model.setTyped(id, $0) }),
                    placeholder: "위 문장을 보면서 적어 주세요",
                    onSubmit: { model.migrate(id) }
                )
                .frame(minHeight: 40)
                .fixedSize(horizontal: false, vertical: true)

                if passed {
                    Label("통과했어요. 필요하면 자유롭게 다듬은 뒤 옮기세요.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Text("원문과 \(Int(model.ratio(id) * 100))% 일치 · \(Int(model.threshold * 100))% 이상이면 통과")
                        .foregroundStyle(.secondary)
                }
                Text("붙여넣기는 막혀 있어요.").font(.caption).foregroundStyle(.tertiary)

                HStack {
                    Button("취소") { model.mode = .overview }
                    Spacer()
                    Button("옮기기 (Enter)") { model.migrate(id) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!passed)
                }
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
            VStack(alignment: .leading, spacing: 14) {
                PanelTitle(text: "미루기")
                Text(candidate.text).font(.title3)
                HStack {
                    Button("내일") { date = tomorrow.noon() }
                    Button("모레") { date = model.today.adding(days: 2).noon() }
                    Button("일주일 뒤") { date = model.today.adding(days: 7).noon() }
                }
                DatePicker("", selection: $date, in: tomorrow.noon()..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "ko_KR"))
                Text("\(JournalDate(date: date).longLabel) 아침 정리에 다시 나와요.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("취소") { model.mode = .overview }
                    Spacer()
                    Button("미루기") { model.decide(id, .postpone(to: JournalDate(date: date))) }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}

private struct SplitPanel: View {
    let model: ReviewModel
    let id: Int
    @State private var parts: [String] = ["", ""]

    var body: some View {
        if let candidate = model.candidate(id) {
            VStack(alignment: .leading, spacing: 14) {
                PanelTitle(text: "쪼개기")
                Text(candidate.text).font(.title3)
                Text("바로 손댈 수 있는 작은 일로 나눠 적어 주세요. 각각 새 일로 오늘에 들어가요.")
                    .foregroundStyle(.secondary)
                ForEach(parts.indices, id: \.self) { index in
                    HStack {
                        TextField("작은 일 \(index + 1)", text: $parts[index])
                            .textFieldStyle(.roundedBorder)
                        if parts.count > 1 {
                            Button {
                                parts.remove(at: index)
                            } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless)
                        }
                    }
                }
                Button("+ 한 줄 더") { parts.append("") }
                    .buttonStyle(.link)
                HStack {
                    Button("취소") { model.mode = .overview }
                    Spacer()
                    Button("쪼개기") {
                        model.decide(id, .split(parts.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }))
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}
