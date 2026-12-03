import SwiftUI
import UIKit

/// 맥 앱(App/Theme.swift)·안드로이드(ui/Theme.kt)와 같은 색.
enum Theme {
    static let accent = Color(light: 0xD43C27, dark: 0xD9452F)
    static let accentDecor = Color(light: 0xEE5A46, dark: 0xF26B59)
    static let accentSoft = Color(light: 0xFDECE9, dark: 0x3A2522)

    static let background = Color(light: 0xF3F4F6, dark: 0x1B1B1D)
    static let card = Color(light: 0xFFFFFF, dark: 0x2B2B2E)
    static let line = Color(light: 0xE5E6EA, dark: 0x3A3A3E)
    static let chip = Color(light: 0xF0F1F3, dark: 0x38383C)

    static let text = Color(light: 0x1F2329, dark: 0xF1F1F3)
    static let text2 = Color(light: 0x6B7280, dark: 0xA1A1A8)
    static let text3 = Color(light: 0x9CA3AF, dark: 0x75757C)

    static let inbox = Color(light: 0x137A6D, dark: 0x5AD6C4)
    static let success = Color(light: 0x1E8A5C, dark: 0x45C98F)
    static let warning = Color(light: 0xC2700F, dark: 0xF5AA55)

    static let radius: CGFloat = 10

    // 간격 기준(맥·안드로이드와 같음): 가장자리 16, 묶음 사이 12, 줄 사이 6, 카드 안쪽 12.
    static let edge: CGFloat = 16
    static let sectionGap: CGFloat = 12
    static let rowGap: CGFloat = 6
    static let cardPadding: CGFloat = 12
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension View {
    func card() -> some View {
        background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(Theme.card))
    }
}

/// 동그란 체크 표시.
struct CheckCircle: View {
    var isOn: Bool
    var color: Color
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            if isOn {
                Circle().fill(color)
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(.white)
            } else {
                Circle().strokeBorder(color, lineWidth: 1.6)
            }
        }
        .frame(width: size, height: size)
    }
}

/// 빨간 동그라미 안 체크(앱 배지).
struct AppBadge: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Theme.accent)
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.45, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

/// 둥근 작은 표시(↻N, 마감).
struct Chip: View {
    let text: String
    var color: Color = Theme.text2
    var fill: Color = Theme.chip
    var symbol: String?

    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .semibold)) }
            Text(text).font(.system(size: 11, weight: .semibold)).monospacedDigit()
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(Capsule().fill(fill))
        .fixedSize()
    }
}
