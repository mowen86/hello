import Foundation

public struct LyricLine: Equatable {
    public let timeMs: Int
    public let text: String
    public init(timeMs: Int, text: String) {
        self.timeMs = timeMs
        self.text = text
    }
}

public enum Lyrics {
    private static let tag = try! NSRegularExpression(pattern: "\\[(\\d{1,3}):(\\d{2})(?:[.:](\\d{1,3}))?\\]")

    /// 解析标准 / 增强 LRC；同一行多时间戳会分别展开，按时间升序排列。
    public static func parse(_ content: String) -> [LyricLine] {
        var out: [LyricLine] = []
        for raw in content.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw).trimmingCharacters(in: .whitespacesAndNewlines)
            let ns = line as NSString
            let matches = tag.matches(in: line, range: NSRange(location: 0, length: ns.length))
            if matches.isEmpty { continue }
            let text = tag.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: ns.length),
                                                    withTemplate: "").trimmingCharacters(in: .whitespaces)
            if text.isEmpty { continue }
            for m in matches {
                let min = Int(ns.substring(with: m.range(at: 1))) ?? 0
                let sec = Int(ns.substring(with: m.range(at: 2))) ?? 0
                var frac = 0
                if m.range(at: 3).location != NSNotFound {
                    let s = ns.substring(with: m.range(at: 3))
                    frac = (Int(s) ?? 0) * (s.count == 1 ? 100 : s.count == 2 ? 10 : 1)
                }
                out.append(LyricLine(timeMs: (min * 60 + sec) * 1000 + frac, text: text))
            }
        }
        return out.sorted { $0.timeMs < $1.timeMs }
    }

    /// 歌词只显示两行：当前行 + 下一行。
    public static func window(_ lines: [LyricLine], at posMs: Int) -> [LyricLine] {
        guard !lines.isEmpty else { return [] }
        var active = 0
        for (i, line) in lines.enumerated() {
            if line.timeMs <= posMs { active = i } else { break }
        }
        return Array(lines[active..<min(lines.count, active + 2)])
    }

    /// 卡拉OK逐字进度 0..1（默认普通两行显示，由用户选择开启）。
    public static func ktvProgress(_ lines: [LyricLine], at posMs: Int) -> Double {
        guard !lines.isEmpty else { return 0 }
        var active = 0
        for (i, line) in lines.enumerated() {
            if line.timeMs <= posMs { active = i } else { break }
        }
        let start = lines[active].timeMs
        let end = active + 1 < lines.count ? lines[active + 1].timeMs : start + 4000
        return min(1, max(0, Double(posMs - start) / Double(max(1, end - start))))
    }
}
