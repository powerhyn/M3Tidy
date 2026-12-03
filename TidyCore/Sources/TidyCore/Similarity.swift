import Foundation

/// 베껴 쓰기 검사. 띄어쓰기·문장부호·대소문자를 무시하고, 한글은 자모 단위로 비교한다.
public enum Similarity {
    public static let defaultThreshold = 0.8

    public static func passes(original: String, typed: String, threshold: Double = defaultThreshold) -> Bool {
        guard !normalized(typed).isEmpty else { return false }
        return ratio(original, typed) >= threshold
    }

    /// 0.0(전혀 다름) ~ 1.0(같음).
    public static func ratio(_ a: String, _ b: String) -> Double {
        let x = normalized(a), y = normalized(b)
        let longest = max(x.count, y.count)
        guard longest > 0 else { return 1.0 }
        return 1.0 - Double(editDistance(x, y)) / Double(longest)
    }

    static func normalized(_ s: String) -> [Unicode.Scalar] {
        let ignored = CharacterSet.whitespacesAndNewlines
            .union(.punctuationCharacters)
            .union(.symbols)
        // NFD로 풀면 한글 음절이 초성·중성·종성 자모로 나뉜다.
        return s.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars.filter { !ignored.contains($0) }
    }

    static func editDistance(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        var current = Array(repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }
}
