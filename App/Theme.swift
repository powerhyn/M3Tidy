import AppKit
import SwiftUI

/// 따뜻한 토마토 레드 강조색, 연회색 바탕 위 흰 카드, 동그란 체크박스.
enum Theme {
    /// 버튼·글자용(흰 글자 대비 4.5:1 이상). 시안 design/style.css 의 --accent-strong.
    static let accent = Color(light: 0xD43C27, dark: 0xD9452F)
    /// 진행 원·막대 같은 장식용. --accent.
    static let accentDecor = Color(light: 0xEE5A46, dark: 0xF26B59)
    static let accentSoft = Color(light: 0xFDECE9, dark: 0x3A2522)
    static let accentLine = Color(light: 0xF5C2B9, dark: 0x6B3329)
    /// 3번 넘게 옮긴 항목 카드 바탕.
    static let redCard = Color(light: 0xFFF8F6, dark: 0x33221F)

    static let background = Color(light: 0xF3F4F6, dark: 0x1B1B1D)
    static let sidebar = Color(light: 0xFAFAFB, dark: 0x232325)
    static let card = Color(light: 0xFFFFFF, dark: 0x2B2B2E)
    static let cardHover = Color(light: 0xF7F7F9, dark: 0x323236)
    static let line = Color(light: 0xE5E6EA, dark: 0x3A3A3E)

    static let text = Color(light: 0x1F2329, dark: 0xF1F1F3)
    static let textSecondary = Color(light: 0x6B7280, dark: 0xA1A1A8)
    static let textTertiary = Color(light: 0x9CA3AF, dark: 0x75757C)

    static let carried = Color(light: 0x2A6FD6, dark: 0x7FB2FF)
    static let scheduled = Color(light: 0x6A4CD6, dark: 0xB9A6FA)
    static let inbox = Color(light: 0x137A6D, dark: 0x5AD6C4)
    static let success = Color(light: 0x1E8A5C, dark: 0x45C98F)
    static let successDecor = Color(light: 0x2FB27C, dark: 0x45C98F)
    static let warning = Color(light: 0xC2700F, dark: 0xF5AA55)

    static let radius: CGFloat = 10

    // AppKit 쪽(입력칸 등)에서 쓰는 같은 색
    static let nsAccent = NSColor(light: 0xEE5A46, dark: 0xF26B59)
    static let nsCard = NSColor(light: 0xFFFFFF, dark: 0x2B2B2E)
    static let nsLine = NSColor(light: 0xE5E6EA, dark: 0x3A3A3E)
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(light: light, dark: dark))
    }
}

extension NSColor {
    convenience init(light: UInt32, dark: UInt32) {
        self.init(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - 카드

struct CardModifier: ViewModifier {
    var padding: CGFloat = 14
    var fill: Color = Theme.card

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(fill)
                    .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 14, fill: Color = Theme.card) -> some View {
        modifier(CardModifier(padding: padding, fill: fill))
    }
}

// MARK: - 동그란 체크박스

struct CheckCircle: View {
    var isOn: Bool
    var color: Color = Theme.accent
    var symbol: String = "checkmark"
    var size: CGFloat = 20

    var body: some View {
        ZStack {
            if isOn {
                Circle().fill(color)
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(.white)
            } else {
                Circle().strokeBorder(color.opacity(0.75), lineWidth: 1.6)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }
}

// MARK: - 버튼

struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, ghost, danger }
    var kind: Kind = .secondary
    var large = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(large ? .system(size: 16, weight: .semibold) : .system(size: 13, weight: .medium))
            .padding(.horizontal, large ? 28 : 12)
            .padding(.vertical, large ? 11 : 6)
            .foregroundStyle(foreground)
            .background(
                RoundedRectangle(cornerRadius: large ? 10 : 7, style: .continuous)
                    .fill(background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: large ? 10 : 7, style: .continuous)
                    .strokeBorder(kind == .secondary ? Theme.line : .clear, lineWidth: 1)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(Rectangle())
    }

    private var foreground: Color {
        switch kind {
        case .primary: .white
        case .secondary: Theme.text
        case .ghost: Theme.textSecondary
        case .danger: Theme.accent
        }
    }

    private var background: Color {
        switch kind {
        case .primary: Theme.accent
        case .secondary: Theme.card
        case .ghost: .clear
        case .danger: Theme.accentSoft
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static func pill(_ kind: PillButtonStyle.Kind, large: Bool = false) -> PillButtonStyle {
        PillButtonStyle(kind: kind, large: large)
    }
}

/// 아이콘만 있는 작은 버튼.
struct IconButton: View {
    let symbol: String
    let help: String
    var color: Color = Theme.textSecondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - 작은 표시

struct Chip: View {
    let text: String
    var color: Color = Theme.textSecondary
    var symbol: String?

    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)) }
            Text(text).font(.system(size: 11, weight: .semibold))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .foregroundStyle(color)
        .background(Capsule().fill(color.opacity(0.12)))
    }
}

struct StatTile: View {
    let value: String
    let label: String
    var color: Color = Theme.accent

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct ProgressRing: View {
    let progress: Double
    var size: CGFloat = 64
    var lineWidth: CGFloat = 6

    var body: some View {
        ZStack {
            Circle().stroke(Theme.line, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, progress))
                .stroke(Theme.accentDecor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .opacity(progress > 0 ? 1 : 0)
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.3), value: progress)
        }
        .frame(width: size, height: size)
    }
}

/// 앱 표시: 강조색 원 안의 체크리스트 아이콘.
struct AppBadge: View {
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            Circle().fill(Theme.accent)
            Image(systemName: "checklist")
                .font(.system(size: size * 0.48, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

/// 한 줄 입력(SwiftUI TextField)을 카드 모양으로.
struct AddField: View {
    let placeholder: String
    @Binding var text: String
    var onSubmit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.accent)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .foregroundStyle(Theme.text)
                .onSubmit(onSubmit)
        }
        .card(padding: 12)
    }
}

// MARK: - 달력

import BulletCore

/// 테마에 맞춘 월 달력. 일요일 시작, `minimum` 이전 날짜는 고를 수 없다.
struct MonthCalendar: View {
    @Binding var selection: JournalDate
    let minimum: JournalDate
    let today: JournalDate
    var color: Color = Theme.scheduled
    @State private var month: (year: Int, month: Int)

    init(selection: Binding<JournalDate>, minimum: JournalDate, today: JournalDate, color: Color = Theme.scheduled) {
        _selection = selection
        self.minimum = minimum
        self.today = today
        self.color = color
        _month = State(initialValue: (selection.wrappedValue.year, selection.wrappedValue.month))
    }

    /// 일요일부터, 고른 언어의 짧은 요일 이름.
    private var weekdays: [String] { AppLanguage.current.calendar.veryShortWeekdaySymbols }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(JournalDate(month.year, month.month, 1).monthLabel).font(.system(size: 15, weight: .semibold))
                Spacer()
                IconButton(symbol: "chevron.left", help: L("이전 달")) { shift(-1) }
                    .disabled(!canGoBack)
                    .opacity(canGoBack ? 1 : 0.3)
                IconButton(symbol: "chevron.right", help: L("다음 달")) { shift(1) }
            }
            HStack(spacing: 0) {
                ForEach(weekdays.indices, id: \.self) { i in
                    Text(weekdays[i])
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(i == 0 ? Theme.accent.opacity(0.8) : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            let cells = days
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
                ForEach(cells.indices, id: \.self) { i in
                    if let day = cells[i] { dayCell(day) } else { Color.clear.frame(height: 34) }
                }
            }
        }
    }

    private func dayCell(_ day: JournalDate) -> some View {
        let enabled = day >= minimum
        let selected = day == selection
        return Button {
            selection = day
        } label: {
            Text("\(day.day)")
                .font(.system(size: 13, weight: selected ? .bold : .regular))
                .foregroundStyle(selected ? .white : (enabled ? Theme.text : Theme.textTertiary))
                .frame(width: 32, height: 32)
                .background(Circle().fill(selected ? color : .clear))
                .overlay(Circle().strokeBorder(day == today && !selected ? Theme.accent.opacity(0.6) : .clear, lineWidth: 1.2))
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private var canGoBack: Bool {
        (month.year, month.month) > (minimum.year, minimum.month)
    }

    private func shift(_ delta: Int) {
        var m = month.month + delta, y = month.year
        if m < 1 { m = 12; y -= 1 }
        if m > 12 { m = 1; y += 1 }
        month = (y, m)
    }

    /// 앞쪽 빈칸(nil) + 그 달의 날짜들.
    private var days: [JournalDate?] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let first = JournalDate(month.year, month.month, 1)
        let weekday = calendar.component(.weekday, from: first.noon(calendar: calendar))  // 1 = 일요일
        let count = calendar.range(of: .day, in: .month, for: first.noon(calendar: calendar))?.count ?? 30
        return Array(repeating: nil, count: weekday - 1) + (1...count).map { JournalDate(month.year, month.month, $0) }
    }
}

// MARK: - 마감 날짜

/// 할 일 줄에 붙는 마감 칩. 지났으면 빨강, 오늘·내일은 주황.
struct DueChip: View {
    let due: JournalDate
    let today: JournalDate

    var body: some View {
        let (text, style) = due.dueLabel(today: today)
        Chip(text: text, color: Self.color(style), symbol: "flag.fill")
            .help(L("마감 %@", due.longLabel))
    }

    static func color(_ style: DueStyle) -> Color {
        switch style {
        case .overdue: Theme.accent
        case .soon: Theme.warning
        case .later: Theme.scheduled
        }
    }
}

/// 마감 날짜 고르기: 빠른 선택 + 달력. 팝업 대신 그 자리에 펼친다(아침 정리 화면은 팝업을 쓸 수 없다).
struct DuePicker: View {
    @Binding var due: JournalDate?
    let today: JournalDate
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                quick(L("마감 없음"), nil)
                quick(L("오늘"), today)
                quick(L("내일"), today.adding(days: 1))
                quick(L("일주일 뒤"), today.adding(days: 7))
            }
            MonthCalendar(
                selection: Binding(get: { due ?? today }, set: { due = $0; onDone() }),
                minimum: today,
                today: today,
                color: Theme.scheduled
            )
        }
    }

    private func quick(_ title: String, _ value: JournalDate?) -> some View {
        Button(title) {
            due = value
            onDone()
        }
        .buttonStyle(.pill(due == value ? .primary : .secondary))
        .controlSize(.small)
    }
}

/// 마감 칩 모양의 버튼(없으면 "ASAP"). 누르면 DuePicker를 펼친다.
struct DueButton: View {
    let due: JournalDate?
    let today: JournalDate
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: due == nil ? "flag" : "flag.fill").font(.system(size: 9, weight: .bold))
                Text(due.map { $0.dueLabel(today: today).text } ?? "ASAP").font(.system(size: 11, weight: .semibold))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(due.map { DueChip.color($0.dueLabel(today: today).style) } ?? Theme.textSecondary)
            .background(Capsule().fill((due.map { DueChip.color($0.dueLabel(today: today).style) } ?? Theme.textSecondary).opacity(0.12)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(L("마감 날짜 정하기 (없으면 ASAP)"))
    }
}

/// 할 일 추가 칸 + 마감 날짜. 추가하면 글과 마감을 비운다.
struct DueAddField: View {
    let placeholder: String
    @Binding var text: String
    let today: JournalDate
    let onSubmit: (String, JournalDate?) -> Void
    @State private var due: JournalDate?
    @State private var picking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.accent)
                TextField(placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.text)
                    .onSubmit {
                        onSubmit(text, due)
                        due = nil
                        picking = false
                    }
                DueButton(due: due, today: today) { picking.toggle() }
            }
            if picking {
                DuePicker(due: $due, today: today) { picking = false }
            }
        }
        .card(padding: 12)
    }
}
