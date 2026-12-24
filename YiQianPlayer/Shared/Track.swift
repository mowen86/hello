import Foundation

public struct Track: Equatable, Identifiable {
    public let id: String
    public let url: URL
    public let title: String
    public let artist: String
    public let album: String
    public let format: AudioFormatInfo

    public init(url: URL, title: String? = nil, artist: String? = nil, album: String? = nil) {
        self.id = url.absoluteString
        self.url = url
        let base = url.deletingPathExtension().lastPathComponent
        let parts = base.split(separator: "-", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
        self.title = title ?? (parts.count > 1 ? parts[1] : base)
        self.artist = artist ?? (parts.count > 1 ? parts[0] : "未知艺人")
        self.album = album ?? "本地音乐"
        self.format = AudioFormat.detect(url: url)
    }

    public var lyricURL: URL { url.deletingPathExtension().appendingPathExtension("lrc") }
}

public enum PlayMode: Int, CaseIterable {
    case order = 0, loopAll = 1, loopOne = 2, shuffle = 3
    public var label: String {
        switch self {
        case .order: return "列表顺序"
        case .loopAll: return "列表循环"
        case .loopOne: return "单曲循环"
        case .shuffle: return "列表随机"
        }
    }
}

public struct PlaybackQueue {
    public private(set) var tracks: [Track] = []
    public private(set) var index: Int = 0
    public var mode: PlayMode = .order

    public init() {}

    public mutating func set(_ tracks: [Track], startAt index: Int = 0) {
        self.tracks = tracks
        self.index = tracks.isEmpty ? 0 : min(max(0, index), tracks.count - 1)
    }

    public var current: Track? {
        tracks.isEmpty ? nil : tracks[min(max(0, index), tracks.count - 1)]
    }

    @discardableResult
    public mutating func next(auto: Bool = false) -> Track? {
        guard !tracks.isEmpty else { return nil }
        if mode == .shuffle && tracks.count > 1 {
            var n = index
            while n == index { n = Int.random(in: 0..<tracks.count) }
            index = n
        } else if mode == .order && auto && index + 1 >= tracks.count {
            return nil
        } else {
            index = (index + 1) % tracks.count
        }
        return current
    }

    @discardableResult
    public mutating func previous() -> Track? {
        guard !tracks.isEmpty else { return nil }
        index = (index - 1 + tracks.count) % tracks.count
        return current
    }

    public mutating func remove(at i: Int) {
        guard i >= 0 && i < tracks.count else { return }
        tracks.remove(at: i)
        if tracks.isEmpty { index = 0 }
        else if i < index { index -= 1 }
        else if index >= tracks.count { index = tracks.count - 1 }
    }
}

public struct SkinPalette: Equatable, Identifiable {
    public let id: String
    public let name: String
    public let primary: UInt32
    public let deep: UInt32
    public let background: UInt32

    public static let presets: [SkinPalette] = [
        SkinPalette(id: "sky", name: "晴空浅蓝（默认）", primary: 0xB8DDF5, deep: 0x4E97DD, background: 0xFFFBF5),
        SkinPalette(id: "mist", name: "晨雾蓝", primary: 0xD4E9FA, deep: 0x5B8FC8, background: 0xFAFCFF),
        SkinPalette(id: "sakura", name: "浅樱粉", primary: 0xF6D8E4, deep: 0xD47C9E, background: 0xFFF9FB),
        SkinPalette(id: "mint", name: "薄荷青", primary: 0xCFEDE3, deep: 0x4DA68C, background: 0xF7FCFA),
        SkinPalette(id: "cream", name: "暖杏白", primary: 0xF5E2C8, deep: 0xC99154, background: 0xFFFBF4),
        SkinPalette(id: "night", name: "静夜蓝", primary: 0xBFD5EE, deep: 0x3B6FA8, background: 0xF2F7FD)
    ]
}

public enum ShareText {
    public static let app = """
    推荐「忆芊播放器」
    以极简美学重塑音频聆听体验，浅蓝与暖白配色，专注还原声音本真。
    支持 FLAC / APE / ALAC / WAV / AIFF 无损直解、18 段 DSP/EQ 自定义、黑胶唱片旋转、实时频谱、同步歌词与卡拉OK模式、音量调节与断点续播。
    可在应用商店搜索「忆芊播放器」下载体验。
    """
}
