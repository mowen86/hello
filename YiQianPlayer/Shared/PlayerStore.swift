import AVFoundation
import Foundation
import SwiftUI

#if os(macOS)
public typealias YiQianImage = NSImage
#else
public typealias YiQianImage = UIImage
#endif

/// 忆芊播放器跨平台状态中心（iOS / macOS 共用）
public final class PlayerStore: NSObject, ObservableObject, YiQianAudioEngineDelegate {
    @Published public var library: [Track] = []
    @Published public var queue: PlaybackQueue = PlaybackQueue()
    @Published public var current: Track?
    @Published public var isPlaying = false
    @Published public var position: TimeInterval = 0
    @Published public var duration: TimeInterval = 0
    @Published public var volume: Float = 1.0
    @Published public var spectrumBands: [Float] = Array(repeating: 0, count: SpectrumAnalyzer.bands)
    @Published public var lyrics: [LyricLine] = []
    @Published public var coverData: Data? = nil
    @Published public var ktv = true
    @Published public var discAngle: Double = 0
    @Published public var showSpectrum = true
    @Published public var skin = SkinPalette.presets[0]
    @Published public var customBgImage: YiQianImage? = nil
    @Published public var eq = EqualizerState()
    @Published public var showingEQ = false
    @Published public var showingQueue = false
    @Published public var tab = 0
    @Published public var loggedIn = false
    @Published public var nickname = ""
    @Published public var message = ""
    @Published public var favorites: Set<String> = []

    public let engine = YiQianAudioEngine()
    private var timer: Timer?
    private let defaults = UserDefaults.standard
    private let demoFileName = "陈慧娴 - 千千阕歌.flac"

    public override init() {
        super.init()
        engine.delegate = self
        loadSettings()
        loadLibraryFromCache()
        seedDemoTrack()
        scanLocalMusic(announce: false)
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.position = self.engine.currentTime
            self.duration = self.engine.duration
            self.isPlaying = self.engine.isPlaying
            // 黑胶唱片：播放时 9 秒/圈匀速旋转，暂停停在原角度
            if self.isPlaying {
                self.discAngle = (self.discAngle + 0.08 / 9.0 * 360.0).truncatingRemainder(dividingBy: 360.0)
            }
            if self.showSpectrum {
                self.spectrumBands = self.engine.spectrumBands
            } else {
                self.spectrumBands = Array(repeating: 0, count: SpectrumAnalyzer.bands)
            }
            self.saveProgress()
        }
    }

    deinit { timer?.invalidate() }

    // MARK: - 设置持久化

    private func loadSettings() {
        volume = defaults.float(forKey: "yiqian_volume")
        if volume <= 0 { volume = 1 }
        engine.volume = volume
        ktv = defaults.object(forKey: "yiqian_ktv") == nil
            ? true : defaults.bool(forKey: "yiqian_ktv")
        showSpectrum = defaults.object(forKey: "yiqian_show_spectrum") == nil
            ? true : defaults.bool(forKey: "yiqian_show_spectrum")
        loggedIn = defaults.bool(forKey: "yiqian_logged_in")
        nickname = defaults.string(forKey: "yiqian_nickname") ?? ""
        let mode = PlayMode(rawValue: defaults.integer(forKey: "yiqian_play_mode")) ?? .order
        queue.mode = mode
        if let id = defaults.string(forKey: "yiqian_skin"),
           let found = SkinPalette.presets.first(where: { $0.id == id }) {
            skin = found
        }
        if let data = try? Data(contentsOf: backgroundImageURL) {
            customBgImage = YiQianImage(data: data)
        }
        let gains = defaults.array(forKey: "yiqian_eq_gains") as? [Float]
        eq = EqualizerState(gains: gains, preampDb: defaults.float(forKey: "yiqian_eq_preamp"),
                            preset: defaults.string(forKey: "yiqian_eq_preset") ?? "平直",
                            active: defaults.bool(forKey: "yiqian_eq_active"))
        engine.equalizer = eq
        engine.configureEQ()
        if let arr = defaults.array(forKey: "yiqian_favorites") as? [String] {
            favorites = Set(arr)
        }
    }

    public func toggleFavorite(_ path: String) {
        if favorites.contains(path) {
            favorites.remove(path)
            message = "已取消收藏"
        } else {
            favorites.insert(path)
            message = "已加入收藏"
        }
        defaults.set(Array(favorites), forKey: "yiqian_favorites")
    }

    private func saveProgress() {
        if let cur = current {
            defaults.set(cur.url.absoluteString, forKey: "yiqian_resume_path")
            defaults.set(position, forKey: "yiqian_resume_pos")
        }
    }

    public func setVolume(_ v: Float) {
        volume = min(1, max(0, v))
        engine.volume = volume
        defaults.set(volume, forKey: "yiqian_volume")
    }

    public func toggleKtv() {
        ktv.toggle()
        defaults.set(ktv, forKey: "yiqian_ktv")
    }

    public func toggleSpectrum() {
        showSpectrum.toggle()
        defaults.set(showSpectrum, forKey: "yiqian_show_spectrum")
    }

    private var backgroundImageURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("yiqian_skin_bg.jpg")
    }

    public func selectSkin(_ p: SkinPalette) {
        skin = p
        defaults.set(p.id, forKey: "yiqian_skin")
    }

    /// 上传图片作为全局背景（本地持久化）。
    public func setCustomBackground(_ data: Data) {
        guard let img = YiQianImage(data: data) else { return }
        try? data.write(to: backgroundImageURL)
        customBgImage = img
    }

    /// 清除上传的背景图片，恢复皮肤渐变背景。
    public func clearCustomBackground() {
        try? FileManager.default.removeItem(at: backgroundImageURL)
        customBgImage = nil
    }

    public func setPlayMode(_ m: PlayMode) {
        queue.mode = m
        defaults.set(m.rawValue, forKey: "yiqian_play_mode")
    }

    public func applyEQ() {
        engine.equalizer = eq
        engine.configureEQ()
        defaults.set(eq.gains, forKey: "yiqian_eq_gains")
        defaults.set(eq.preampDb, forKey: "yiqian_eq_preamp")
        defaults.set(eq.preset, forKey: "yiqian_eq_preset")
        defaults.set(eq.active, forKey: "yiqian_eq_active")
        message = eq.active ? "EQ 已应用（\(eq.preset)）" : "EQ 已关闭（直通）"
    }

    public func login(provider: String) {
        loggedIn = true
        nickname = provider == "qq" ? "QQ 用户" : provider == "wechat" ? "微信用户" : "忆芊用户"
        defaults.set(true, forKey: "yiqian_logged_in")
        defaults.set(nickname, forKey: "yiqian_nickname")
        message = "已登录，可使用 FTP / 网盘连接"
    }

    public func logout() {
        loggedIn = false
        nickname = ""
        defaults.set(false, forKey: "yiqian_logged_in")
        message = "已退出登录"
    }

    // MARK: - 曲库与内置测试音乐

    private func documentsDir() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private func demoURL() -> URL {
        documentsDir().appendingPathComponent("music/demo/\(demoFileName)")
    }

    /// 首次启动释放随包内置的《陈慧娴 - 千千阕歌.flac》；用户删除后不再自动恢复。
    public func seedDemoTrack() {
        guard !defaults.bool(forKey: "yiqian_demo_deleted") else { return }
        let out = demoURL()
        let fm = FileManager.default
        let existingSize = (try? out.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        if !fm.fileExists(atPath: out.path) || existingSize < 1024 {
            guard let asset = Bundle.main.url(forResource: "qianqianquege", withExtension: "flac")
                    ?? Bundle.main.url(forResource: "陈慧娴 - 千千阕歌", withExtension: "flac") else { return }
            try? fm.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.copyItem(at: asset, to: out)
        }
        if fm.fileExists(atPath: out.path) && !library.contains(where: { $0.url == out }) {
            library.append(Track(url: out, title: "千千阕歌", artist: "陈慧娴"))
            saveCache()
        }
    }

    public var demoExists: Bool {
        FileManager.default.fileExists(atPath: demoURL().path)
    }

    public var demoDeleted: Bool { defaults.bool(forKey: "yiqian_demo_deleted") }

    public func deleteDemoTrack() {
        let out = demoURL()
        try? FileManager.default.removeItem(at: out)
        defaults.set(true, forKey: "yiqian_demo_deleted")
        library.removeAll { $0.url == out }
        queue.set(queue.tracks.filter { $0.url != out }, startAt: 0)
        if current?.url == out { engine.stop() }
        saveCache()
        message = "内置测试音乐已删除"
    }

    public func restoreDemoTrack() {
        defaults.set(false, forKey: "yiqian_demo_deleted")
        seedDemoTrack()
        message = "内置测试音乐已恢复"
    }

    private func cacheURL() -> URL { documentsDir().appendingPathComponent("yiqian_library.json") }

    private func loadLibraryFromCache() {
        guard let data = try? Data(contentsOf: cacheURL()),
              let paths = try? JSONDecoder().decode([String].self, from: data) else { return }
        library = paths.map { Track(url: URL(fileURLWithPath: $0)) }
    }

    private func saveCache() {
        let paths = library.map { $0.url.path }
        if let data = try? JSONEncoder().encode(paths) {
            try? data.write(to: cacheURL())
        }
    }

    /// 扫描本地音乐目录（iOS：文档目录与导入；macOS：音乐目录与 Foobar2000 目录）
    public func scanLocalMusic(announce: Bool) {
        let fm = FileManager.default
        var roots: [URL] = [documentsDir()]
        #if os(macOS)
        roots.append(fm.homeDirectoryForCurrentUser.appendingPathComponent("Music"))
        roots.append(URL(fileURLWithPath: "/Volumes/音乐/Foobar2000"))
        roots.append(URL(fileURLWithPath: "/Users/Shared/Music"))
        #endif
        var found: [Track] = []
        for root in roots {
            guard let e = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey],
                                        options: [.skipsHiddenFiles]) else { continue }
            for case let url as URL in e {
                let info = AudioFormat.detect(url: url)
                guard info.playable else { continue }
                if !found.contains(where: { $0.url == url }) {
                    found.append(Track(url: url))
                }
            }
        }
        for t in found where !library.contains(where: { $0.url == t.url }) { library.append(t) }
        if queue.tracks.isEmpty { queue.set(library) }
        saveCache()
        if announce { message = "扫描完成，共 \(library.count) 首" }
    }

    public func importFiles(_ urls: [URL]) {
        let fm = FileManager.default
        let target = documentsDir().appendingPathComponent("music/imported")
        try? fm.createDirectory(at: target, withIntermediateDirectories: true)
        var added = 0
        for url in urls {
            let info = AudioFormat.detect(url: url)
            guard info.playable else { continue }
            let dest = target.appendingPathComponent(url.lastPathComponent)
            if url != dest {
                try? fm.copyItem(at: url, to: dest)
            }
            if !library.contains(where: { $0.url == dest }) {
                library.append(Track(url: dest))
                added += 1
            }
        }
        saveCache()
        message = "已导入 \(added) 首"
    }

    // MARK: - 播放控制

    public func play(_ track: Track, from list: [Track]? = nil) {
        guard track.format.playable else {
            message = "\(track.format.label) 暂不支持：\(track.format.decoder)"
            return
        }
        let list = list ?? library
        if let idx = list.firstIndex(where: { $0.url == track.url }) {
            queue.set(list, startAt: idx)
        }
        openCurrent()
    }

    private func openCurrent() {
        guard let t = queue.current else { return }
        current = t
        if engine.load(url: t.url) {
            loadLyrics(for: t)
            engine.play()
            isPlaying = true
            saveProgress()
        } else {
            message = "无法解码：\(t.title)"
        }
    }

    public func togglePlay() {
        if isPlaying { engine.pause(); isPlaying = false }
        else if current != nil { engine.play(); isPlaying = true }
        else if let first = queue.current { play(first) }
    }

    public func next(auto: Bool = false) {
        guard let t = queue.next(auto: auto) else {
            if auto { engine.pause(); isPlaying = false }
            return
        }
        current = t
        engine.load(url: t.url)
        loadLyrics(for: t)
        engine.play()
        isPlaying = true
    }

    public func previous() {
        guard let t = queue.previous() else { return }
        current = t
        engine.load(url: t.url)
        loadLyrics(for: t)
        engine.play()
        isPlaying = true
    }

    public func seek(to seconds: TimeInterval) {
        engine.seek(to: seconds)
        position = seconds
    }

    public func removeFromQueue(_ index: Int) {
        queue.remove(at: index)
    }

    public var lyricsWindow: [LyricLine] {
        Lyrics.window(lyrics, at: Int(position * 1000))
    }

    public var ktvProgress: Double {
        Lyrics.ktvProgress(lyrics, at: Int(position * 1000))
    }

    /// 读取音频文件内嵌封面（ID3 APIC / MP4 covr / FLAC 等由 AVFoundation 解析），无封面时界面回退默认「忆芊」唱片。
    private func loadCoverArt(for track: Track) {
        let asset = AVURLAsset(url: track.url)
        var found: Data? = nil
        for item in asset.commonMetadata where item.commonKey == .commonKeyArtwork {
            if let d = item.dataValue { found = d; break }
            if let s = item.stringValue, let d = Data(base64Encoded: s) { found = d; break }
        }
        coverData = found
    }

    private func loadLyrics(for track: Track) {
        loadCoverArt(for: track)
        if let text = try? String(contentsOf: track.lyricURL, encoding: .utf8) {
            lyrics = Lyrics.parse(text)
            return
        }
        lyrics = []
        fetchOnlineLyrics(for: track)
    }

    /// 在线自动搜索并下载最新歌词（LRCLIB），缓存到音频同目录。
    public func fetchOnlineLyrics(for track: Track) {
        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        comps.queryItems = [
            URLQueryItem(name: "artist_name", value: track.artist),
            URLQueryItem(name: "track_name", value: track.title)
        ]
        guard let url = comps.url else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self, let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let lrc = json["syncedLyrics"] as? String ?? json["plainLyrics"] as? String else { return }
            let lines = Lyrics.parse(lrc)
            guard !lines.isEmpty else { return }
            try? lrc.write(to: track.lyricURL, atomically: true, encoding: .utf8)
            if self.current?.url == track.url {
                DispatchQueue.main.async { self.lyrics = lines }
            }
        }.resume()
    }

    /// 首页治愈日推卡片标题 / 副标题：有上次退出记录则显示续播曲目与进度。
    public var heroTitle: String {
        if let saved = defaults.string(forKey: "yiqian_resume_path"),
           let t = library.first(where: { $0.url.absoluteString == saved }) {
            return t.title
        }
        return "治愈钢琴时光"
    }

    public var heroSub: String {
        if let saved = defaults.string(forKey: "yiqian_resume_path"),
           let t = library.first(where: { $0.url.absoluteString == saved }) {
            let pos = defaults.double(forKey: "yiqian_resume_pos")
            return String(format: "%@ · 上次播放 %02d:%02d", t.artist, Int(pos) / 60, Int(pos) % 60)
        }
        let n = library.filter { $0.format.lossless && $0.format.playable }.count
        return n > 0 ? "本地无损 \(n) 首，随时接入歌单" : "把无损音乐带在身边"
    }

    /// 首页治愈日推卡片：有上次退出记录则从原位置续播，否则随机起播可播放曲目。
    public func onHeroClick(showPlayer: () -> Void) {
        if let saved = defaults.string(forKey: "yiqian_resume_path"),
           let track = library.first(where: { $0.url.absoluteString == saved }) {
            play(track, from: library)
            seek(to: defaults.double(forKey: "yiqian_resume_pos"))
        } else if let first = library.first(where: { $0.format.playable }) {
            let pool = library.shuffled()
            play(first, from: pool)
        } else {
            message = "曲库暂无可播放音频，请先扫描或导入"
            return
        }
        showPlayer()
    }

    public func audioEngineDidUpdate(_ engine: YiQianAudioEngine) {}
    public func audioEngineDidFinish(_ engine: YiQianAudioEngine) {
        if queue.mode == .loopOne { openCurrent() }
        else { next(auto: true) }
    }
}
