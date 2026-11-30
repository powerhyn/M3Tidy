import Foundation

/// 줄 단위 3방향 병합. 기준본(마지막으로 맞춘 내용)에서 각자 지우고 더한 줄을 모두 반영한다.
///
/// - 원격 내용을 바탕으로, 로컬이 지운 줄을 지우고 로컬이 더한 줄을 넣는다.
/// - 로컬이 더한 줄은 바로 앞(없으면 바로 뒤)의 공통 줄 옆에 넣어, 체크처럼 "바뀐 줄"이 제자리에 남게 한다.
/// - 양쪽이 같은 줄을 더했으면 한 번만 넣는다.
public enum LineMerge {
    public static func merge(base: String, local: String, remote: String) -> String {
        let b = splitLines(base), l = splitLines(local), r = splitLines(remote)
        if l == b { return remote }
        if r == b || l == r { return local }

        // 로컬 줄을 기준본과 짝지어 "그대로 둔 줄"과 "더한 줄"로 나눈다.
        var baseCounts = counts(b)
        var isAdded = [Bool](repeating: false, count: l.count)
        for (i, line) in l.enumerated() {
            if let c = baseCounts[line], c > 0 {
                baseCounts[line] = c - 1
            } else {
                isAdded[i] = true
            }
        }
        // 기준본에 남은 것 = 로컬이 지운 줄
        let removedByLocal = baseCounts.filter { $0.value > 0 }

        var result = r
        for (line, n) in removedByLocal {
            for _ in 0..<n {
                if let i = result.firstIndex(of: line) { result.remove(at: i) }  // 원격도 지웠으면 이미 없음
            }
        }

        var addedByRemote = counts(r)
        for (line, n) in counts(b) { addedByRemote[line, default: 0] -= n }

        for (i, line) in l.enumerated() where isAdded[i] {
            if let c = addedByRemote[line], c > 0 {  // 원격도 같은 줄을 더함
                addedByRemote[line] = c - 1
                continue
            }
            var position: Int?
            for j in stride(from: i - 1, through: 0, by: -1) {
                if let k = result.firstIndex(of: l[j]) { position = k + 1; break }
            }
            if position == nil {
                for j in (i + 1)..<max(i + 1, l.count) where !isAdded[j] {
                    if let k = result.firstIndex(of: l[j]) { position = k; break }
                }
            }
            result.insert(line, at: position ?? result.count)
        }
        return joinLines(result)
    }

    private static func counts(_ lines: [String]) -> [String: Int] {
        lines.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }
}
