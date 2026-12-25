import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// 忆芊播放器 · 方案三浅蓝暖白 UI（iOS / macOS 共用）
/// 首页顶部仅保留返回键与标题（无登录、设置、DSP/EQ 按键）；频谱位于进度条下方；歌词固定两行。
public struct ContentView: View {
    @EnvironmentObject var store: PlayerStore
    @State private var showingPlayer = false
    @State private var showingAbout = false
    @State private var showingSkin = false
    @State private var showingSkinImageImporter = false
    @State private var showingLogin = false
    @State private var showingSettings = false
    @State private var showingDemoConfirm = false
    @State private var keyword = ""
    @State private var filterLossless = false
    @State private var showingFileImporter = false
    @State private var showingVolume = false
    @State private var showingPlayerMore = false
    @State private var showingCacheClear = false

    public init() {}

    private var primary: Color { Color(hex: store.skin.primary) }
    private var deep: Color { Color(hex: store.skin.deep) }
    private var background: Color { Color(hex: store.skin.background) }

    /// 全软件统一的单元格 / 卡片 / 频谱底色（一设调用，与 Android 保持一致）。
    private var surface: Color {
        store.customBgImage == nil ? background : background.opacity(0.88)
    }

    /// 按皮肤配色的柔光渐变背景（中心光晕 + 纵向过渡）；上传图片后叠加足够亮的皮肤浅色蒙层，保证深色文字可读。
    @ViewBuilder
    private var skinBackdrop: some View {
        if let img = store.customBgImage {
            ZStack {
                #if os(macOS)
                Image(nsImage: img).resizable().scaledToFill()
                #else
                Image(uiImage: img).resizable().scaledToFill()
                #endif
                LinearGradient(colors: [background.opacity(0.70), background.opacity(0.78)],
                               startPoint: .top, endPoint: .bottom)
            }
        } else {
            ZStack {
                LinearGradient(colors: [primary.opacity(0.42), background, background],
                               startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [primary.opacity(0.42), Color.clear],
                               center: UnitPoint(x: 0.5, y: 0.30), startRadius: 0, endRadius: 320)
            }
        }
    }

    private var filteredLibrary: [Track] {
        store.library.filter { t in
            (!filterLossless || t.format.lossless) &&
            (keyword.isEmpty || t.title.localizedCaseInsensitiveContains(keyword)
                || t.artist.localizedCaseInsensitiveContains(keyword))
        }
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            skinBackdrop.ignoresSafeArea()
            TabView(selection: $store.tab) {
                homeView.tabItem { Label("首页", systemImage: "music.note.house") }.tag(0)
                libraryView.tabItem { Label("本地", systemImage: "folder") }.tag(1)
                discoverView.tabItem { Label("发现", systemImage: "sparkles") }.tag(2)
                mineView.tabItem { Label("我的", systemImage: "person.circle") }.tag(3)
            }
            if let cur = store.current {
                miniPlayer(cur)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 58)
                    .onTapGesture { showingPlayer = true }
            }
        }
        .sheet(isPresented: $showingPlayer) { playerView }
        .sheet(isPresented: $store.showingEQ) { eqView }
        .sheet(isPresented: $store.showingQueue) { queueView }
        .sheet(isPresented: $showingAbout) { aboutView }
        .sheet(isPresented: $showingSkin) { skinView }
        .sheet(isPresented: $showingLogin) { loginView }
        .sheet(isPresented: $showingSettings) { settingsView }
        .sheet(isPresented: $showingFileImporter) { fileImporter }
        .sheet(isPresented: $showingVolume) { volumeSheet }
        .sheet(isPresented: $showingPlayerMore) { playerMoreSheet }
        .alert("删除内置测试音乐", isPresented: $showingDemoConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { store.deleteDemoTrack() }
        } message: {
            Text("删除随软件附带的《陈慧娴 - 千千阕歌.flac》？删除后不再自动恢复，可在个人中心重新添加。")
        }
        .alert("清理缓存", isPresented: $showingCacheClear) {
            Button("取消", role: .cancel) {}
            Button("清理缓存", role: .destructive) { clearAppCache() }
        } message: {
            Text("当前缓存：\(cacheSizeText())\n仅清理应用缓存文件，不删除音乐与播放设置。")
        }
        .alert("提示", isPresented: Binding(get: { !store.message.isEmpty },
                                            set: { if !$0 { store.message = "" } })) {
            Button("好") { store.message = "" }
        } message: { Text(store.message) }
        .accentColor(deep)
    }

    // MARK: - 首页

    private var homeView: some View {
        ScrollView {
            VStack(spacing: 14) {
                // 顶部导航 56pt：仅居中标题（首页不显示返回键）
                HStack {
                    Color.clear.frame(width: 40, height: 40)
                    Spacer()
                    Text("忆芊").font(.system(size: 20, weight: .bold))
                    Spacer()
                    Color.clear.frame(width: 40, height: 40)
                }
                .frame(height: 56)

                // 治愈日推天际卡片（有上次退出记录则显示续播）
                Button { store.onHeroClick(showPlayer: { showingPlayer = true }) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "headphones")
                            .font(.system(size: 28))
                            .foregroundColor(deep)
                            .frame(width: 60, height: 60)
                            .background(surface)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text(store.heroTitle).font(.system(size: 18, weight: .bold)).lineLimit(1)
                            Text(store.heroSub).font(.system(size: 12)).foregroundColor(.secondary).lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(16)
                    .background(primary)
                    .cornerRadius(18)
                }
                .buttonStyle(.plain)

                HStack {
                    chip("轻音乐")
                    chip("无损 \(store.library.filter { $0.format.lossless && $0.format.playable }.count)")
                    chip("\(store.library.count) 首")
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle("精选歌单")
                    ForEach(playlistCards) { card in
                        Button { store.tab = 1 } label: {
                            HStack(spacing: 12) {
                                Image(systemName: card.icon).foregroundColor(deep).frame(width: 36)
                                VStack(alignment: .leading) {
                                    Text(card.title).font(.system(size: 15, weight: .medium))
                                    Text(card.sub).font(.system(size: 12)).foregroundColor(.secondary)
                                }
                                Spacer()
                                Text("\(card.count) 首").font(.system(size: 12)).foregroundColor(.secondary)
                            }
                            .padding(12)
                            .background(surface)
                            .cornerRadius(14)
                        }.buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        sectionTitle("本地音乐库")
                        Spacer()
                        Button("查看全部") { store.tab = 1 }.font(.system(size: 12)).foregroundColor(deep)
                    }
                    ForEach(Array(store.library.prefix(4)), id: \.id) { t in
                        trackRow(t)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).padding(.horizontal, 12).padding(.vertical, 6)
            .background(surface).cornerRadius(14)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.system(size: 16, weight: .bold))
    }

    private struct PlaylistCard: Identifiable {
        let id: String
        let title: String
        let sub: String
        let count: Int
        let icon: String
    }

    private var playlistCards: [PlaylistCard] {
        let lossless = store.library.filter { $0.format.lossless && $0.format.playable }
        let fav = store.library.filter { $0.format.lossless }
        return [
            PlaylistCard(id: "lossless", title: "无损精选", sub: "本地无损直解", count: lossless.count, icon: "waveform"),
            PlaylistCard(id: "recent", title: "最近添加", sub: "最新入库曲目", count: store.library.count, icon: "clock"),
            PlaylistCard(id: "fav", title: "我的收藏", sub: "常用曲目", count: fav.count, icon: "star")
        ]
    }

    private func trackRow(_ t: Track) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "music.note")
                .foregroundColor(deep)
                .frame(width: 40, height: 40)
                .background(primary.opacity(0.35))
                .cornerRadius(10)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.system(size: 15)).lineLimit(1)
                Text("\(t.artist) · \(t.album)").font(.system(size: 12)).foregroundColor(.secondary).lineLimit(1)
            }
            Spacer()
            Text(t.format.label).font(.system(size: 11)).foregroundColor(.secondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { store.play(t, from: store.library); showingPlayer = true }
    }

    // MARK: - 本地 / 发现 / 我的

    private var libraryView: some View {
        VStack(spacing: 10) {
            HStack {
                Color.clear.frame(width: 40, height: 40)
                Spacer()
                Text("本地音乐库").font(.system(size: 20, weight: .bold))
                Spacer()
                // 右上角仅保留扫描按钮（下载/导入图标已取消）
                Button { store.scanLocalMusic(announce: true) } label: {
                    Image(systemName: "arrow.clockwise").foregroundColor(deep)
                        .frame(width: 40, height: 40)
                }
            }.frame(height: 56)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("搜索本地音乐", text: $keyword)
                    .textFieldStyle(.plain)
                if !keyword.isEmpty {
                    Button { keyword = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                }
            }
            .padding(.horizontal, 12).frame(height: 42)
            .background(surface).cornerRadius(14)
            .padding(.horizontal, 16)
            HStack {
                filterChip("所有歌曲", active: !filterLossless) { filterLossless = false }
                filterChip("无损", active: filterLossless) { filterLossless = true }
                Spacer()
            }.padding(.horizontal, 16)
            List(filteredLibrary) { t in
                trackRow(t)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            }
            .listStyle(.plain)
        }
    }

    private func filterChip(_ text: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.system(size: 12))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(active ? primary : Color.white)
                .cornerRadius(14)
        }.buttonStyle(.plain)
    }

    private var discoverView: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("发现").font(.system(size: 20, weight: .bold)).frame(maxWidth: .infinity).frame(height: 56)
                Text("本地无损音乐与快捷操作").font(.system(size: 12)).foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // 发现页不再显示「无损格式专区」「最近播放」「播放设置」
                menuRow("导入本地音乐", icon: "square.and.arrow.down") { showingFileImporter = true }
                menuRow("扫描本地音乐", icon: "arrow.clockwise") { store.scanLocalMusic(announce: true) }
            }.padding(16)
        }
    }

    private var mineView: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("个人中心").font(.system(size: 20, weight: .bold)).frame(maxWidth: .infinity).frame(height: 56)
                Button { showingLogin = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "person.circle.fill").font(.system(size: 44)).foregroundColor(deep)
                        VStack(alignment: .leading) {
                            Text(store.loggedIn ? store.nickname : "点击登录")
                                .font(.system(size: 18, weight: .bold)).foregroundColor(.primary)
                            Text(store.loggedIn ? "已登录 · 可使用 FTP / 网盘" : "登录后可设置 FTP、网盘连接")
                                .font(.system(size: 12)).foregroundColor(.secondary)
                        }
                        Spacer()
                        Text(store.loggedIn ? "退出" : "登录").font(.system(size: 13)).foregroundColor(deep)
                    }.padding(16).background(surface).cornerRadius(18)
                }.buttonStyle(.plain)
                HStack {
                    statCell("\(store.library.count)", "曲库")
                    statCell("\(store.library.filter { $0.format.lossless }.count)", "无损")
                    statCell("0", "收藏")
                }.padding(.vertical, 14).background(surface).cornerRadius(18)
                HStack(spacing: 8) {
                    quickCell("我喜欢", icon: "star") { store.tab = 1 }
                    quickCell("本地", icon: "folder") { store.tab = 1 }
                    quickCell("皮肤", icon: "paintbrush") { showingSkin = true }
                    quickCell("EQ", icon: "slider.horizontal.3") { store.showingEQ = true }
                }.padding(.vertical, 12).background(surface).cornerRadius(18)
                // 个人中心功能列表（无描述文字；扫描与导入合并；底部不再显示版本与格式行）
                menuRow("皮肤管理", icon: "paintbrush") { showingSkin = true }
                menuRow("DSP / EQ 管理", icon: "slider.horizontal.3") { store.showingEQ = true }
                menuRow("我的收藏", icon: "star") { store.tab = 1 }
                menuRow("扫描与导入本地音乐", icon: "arrow.clockwise") { showingFileImporter = true }
                menuRow(store.demoDeleted ? "恢复内置测试音乐" : "内置测试音乐", icon: "trash") {
                    if store.demoDeleted { store.restoreDemoTrack() }
                    else { showingDemoConfirm = true }
                }
                menuRow("播放设置", icon: "gearshape") { showingSettings = true }
                menuRow("清理缓存", icon: "externaldrive") { showingCacheClear = true }
                menuRow("关于忆芊", icon: "info.circle") { showingAbout = true }
                menuRow("分享忆芊播放器", icon: "square.and.arrow.up") { shareApp() }
            }.padding(16).padding(.bottom, 120)
        }
    }

    private func cacheDirURL() -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }

    private func cacheSizeBytes() -> Int64 {
        guard let files = try? FileManager.default.subpathsOfDirectory(atPath: cacheDirURL().path) else { return 0 }
        var total: Int64 = 0
        for f in files {
            let p = cacheDirURL().appendingPathComponent(f)
            if let attr = try? FileManager.default.attributesOfItem(atPath: p.path),
               let size = attr[.size] as? NSNumber { total += size.int64Value }
        }
        return total
    }

    private func cacheSizeText() -> String {
        let bytes = cacheSizeBytes()
        return bytes < 1024 * 1024
            ? String(format: "%.1f KB", Double(bytes) / 1024.0)
            : String(format: "%.1f MB", Double(bytes) / (1024.0 * 1024.0))
    }

    private func clearAppCache() {
        let fm = FileManager.default
        let dir = cacheDirURL()
        if let files = try? fm.subpathsOfDirectory(atPath: dir.path) {
            for f in files { try? fm.removeItem(at: dir.appendingPathComponent(f)) }
        }
        store.message = "已清理缓存"
    }

    private func statCell(_ value: String, _ label: String) -> some View {
        VStack {
            Text(value).font(.system(size: 22, weight: .bold))
            Text(label).font(.system(size: 12)).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity)
    }

    private func quickCell(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 20)).foregroundColor(deep)
                Text(title).font(.system(size: 12)).foregroundColor(.primary)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
    }

    private func menuRow(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundColor(deep).frame(width: 24)
                Text(title).font(.system(size: 15)).foregroundColor(.primary)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13)).foregroundColor(.secondary)
            }
            .padding(14)
            .background(surface)
            .cornerRadius(14)
        }.buttonStyle(.plain)
    }

    // MARK: - 迷你条与播放页

    private func miniPlayer(_ t: Track) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "music.note").foregroundColor(deep)
                .frame(width: 42, height: 42).background(primary).cornerRadius(10)
            VStack(alignment: .leading) {
                Text(t.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                Text(t.artist).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
            }
            Spacer()
            Button { store.togglePlay() } label: {
                Image(systemName: store.isPlaying ? "pause.fill" : "play.fill")
                    .foregroundColor(deep).frame(width: 36, height: 36)
            }
        }
        .padding(8)
        .background(surface.opacity(0.96))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
    }

    private var playerView: some View {
        VStack(spacing: 10) {
            HStack {
                Text(store.current?.title ?? "未选择歌曲")
                    .font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .center)
            }.frame(height: 56)
            Spacer(minLength: 4)
            // 黑胶唱片：浅色皮肤底 + 同心纹路 + 非对称高光（旋转清晰可见）
            // 中央圆形内嵌封面（无封面用默认「忆芊」）+ 无背景无边框加粗卡拉OK歌词；
            // 唱臂随播放进度从外圈扫向内圈；不再显示「歌词·卡拉OK」切换按键
            ZStack {
                ZStack {
                    Circle().fill(primary.opacity(0.62)).frame(width: 220, height: 220)
                    ForEach(0..<8, id: \.self) { i in
                        Circle().stroke(Color.white.opacity(0.55), lineWidth: i % 3 == 0 ? 1.2 : 0.7)
                            .frame(width: 130 + CGFloat(i) * 11, height: 130 + CGFloat(i) * 11)
                    }
                    Circle().trim(from: 0.56, to: 0.68)
                        .stroke(Color.white.opacity(0.55), lineWidth: 3.2)
                        .frame(width: 206, height: 206)
                        .rotationEffect(.degrees(-24))
                    Circle().trim(from: 0.06, to: 0.14)
                        .stroke(Color(hex: 0x7E91AA).opacity(0.30), lineWidth: 1.8)
                        .frame(width: 206, height: 206)
                        .rotationEffect(.degrees(-24))
                }
                .rotationEffect(.degrees(store.discAngle))
                ZStack {
                    if let data = store.coverData {
                        // 音乐文件自带内嵌封面：放大铺满整张圆形唱片
                        EmbeddedCoverView(data: data)
                            .frame(width: 220, height: 220)
                            .clipShape(Circle())
                    } else {
                        Circle().fill(Color.white.opacity(0.92)).frame(width: 96, height: 96)
                        Circle().fill(LinearGradient(colors: [primary, deep.opacity(0.32)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 92, height: 92)
                        if store.lyricsWindow.isEmpty {
                            Text("忆芊").font(.system(size: 34, weight: .bold)).foregroundColor(deep)
                        }
                    }
                    // 唱片中央歌词：完整两行、无背景色、无边框、加粗、所有歌词统一字号
                    VStack(spacing: 4) {
                        ForEach(Array(store.lyricsWindow.enumerated()), id: \.offset) { idx, line in
                            Text(lineText(line.text, index: idx))
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(idx == 0 ? deep : Color.primary.opacity(0.72))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 184, alignment: .center)
                        }
                    }
                    .padding(18)
                    .frame(width: 220, height: 220)
                }
                TonearmOverlay(progress: store.duration > 0 ? CGFloat(store.position / store.duration) : 0,
                               playing: store.isPlaying)
                    .offset(x: 62)
            }
            // 曲目名称已在顶栏显示，此处不再重复
            // 进度条 + 紧随其后的 40 段真实频谱
            Slider(value: Binding(get: { store.position },
                                  set: { store.seek(to: $0) }), in: 0...max(1, store.duration))
            SpectrumBarsView(bands: store.spectrumBands, skin: store.skin,
                             hasBackgroundImage: store.customBgImage != nil)
                .frame(height: 64)
            HStack {
                Text(formatTime(store.position)).font(.system(size: 11)).foregroundColor(.secondary)
                Spacer()
                Text(formatTime(store.duration)).font(.system(size: 11)).foregroundColor(.secondary)
            }
            // 功能按键行（与 Android 统一：搜索歌词 / EQ / 音量 / 收藏 / 分享 / 更多）
            HStack(spacing: 0) {
                Group {
                    Button { if let t = store.current { store.fetchOnlineLyrics(for: t) } } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    Button { showingSettings = true } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    Button { showingVolume = true } label: {
                        Image(systemName: store.volume <= 0.01 ? "speaker.slash" : "speaker.wave.2")
                    }
                    Button { if let t = store.current { store.toggleFavorite(t.url.absoluteString) } } label: {
                        Image(systemName: (store.current.map { store.favorites.contains($0.url.absoluteString) } ?? false)
                              ? "star.fill" : "star")
                    }
                    Button { shareApp() } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    Button { showingPlayerMore = true } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                .font(.system(size: 21))
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
            }
            // 播放控制行：模式 / 上一首 / 细描边圆形播放 / 下一首 / 播放列表
            HStack {
                Button { store.setPlayMode(PlayMode(rawValue: (store.queue.mode.rawValue + 1) % PlayMode.allCases.count)!) } label: {
                    Image(systemName: store.queue.mode == .order ? "arrow.right.arrow.right" :
                            store.queue.mode == .loopOne ? "repeat.1" :
                            store.queue.mode == .shuffle ? "shuffle" : "repeat")
                        .foregroundColor(deep)
                }
                Spacer()
                Button { store.previous() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 26)).foregroundColor(.primary)
                }
                Spacer()
                Button { store.togglePlay() } label: {
                    Image(systemName: store.isPlaying ? "pause" : "play")
                        .font(.system(size: 24)).foregroundColor(deep)
                        .frame(width: 64, height: 64)
                        .background(Color.white.opacity(0.15))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(deep.opacity(0.7), lineWidth: 1.5))
                }
                Spacer()
                Button { store.next() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 26)).foregroundColor(.primary)
                }
                Spacer()
                // 右下角播放列表图标
                Button { store.showingQueue = true } label: {
                    Image(systemName: "list.bullet").foregroundColor(deep)
                }
            }
            // 底部设备 / 音质规格信息行（与 Android 播放页一致，不显示 EQ 胶囊）
            HStack(spacing: 8) {
                Image(systemName: "speaker.wave.2").font(.system(size: 13)).foregroundColor(.secondary)
                Text("设备").font(.system(size: 12)).foregroundColor(.secondary)
                Spacer()
                Text("音质").font(.system(size: 12)).foregroundColor(.secondary)
                Text(store.current?.format.label ?? "音频")
                    .font(.system(size: 11)).foregroundColor(deep)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(surface)
                    .clipShape(Capsule())
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .background(skinBackdrop.ignoresSafeArea())
    }

    /// 点击喇叭弹出的竖向音量卡片：蓝色竖向滑杆 + 百分比（无设置入口）
    private var volumeSheet: some View {
        VStack(spacing: 10) {
            ZStack {
                Slider(value: Binding(get: { store.volume }, set: { store.setVolume($0) }), in: 0...1)
                    .accentColor(Color(hex: 0x2F80ED))
                    .frame(width: 136, height: 30)
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 36, height: 136)
            Text("\(Int(store.volume * 100))%").font(.system(size: 11)).foregroundColor(.secondary)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .background(surface)
        .cornerRadius(16)
        #if os(iOS)
        .presentationDetents([.height(190)])
        #endif
    }

    private var playerMoreSheet: some View {
        VStack(spacing: 12) {
            Text("更多").font(.system(size: 16, weight: .semibold))
            Button("切换歌词显示") {
                store.toggleKtv()
                showingPlayerMore = false
            }
            Button("播放设置") {
                showingPlayerMore = false
                showingSettings = true
            }
            Button("关于忆芊") {
                showingPlayerMore = false
                showingAbout = true
            }
            Button("取消", role: .cancel) { showingPlayerMore = false }
        }
        .padding(20)
        #if os(iOS)
        .presentationDetents([.height(240)])
        #endif
    }

    private func lineText(_ text: String, index: Int) -> String {
        if index == 0 && store.ktv {
            return "\(Int(store.ktvProgress * 100))% \(text)"
        }
        return text
    }

    private func formatTime(_ sec: TimeInterval) -> String {
        guard sec.isFinite && sec >= 0 else { return "00:00" }
        let s = Int(sec)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    // MARK: - 弹层

    private var eqView: some View {
        NavigationStack {
            VStack(spacing: 12) {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(Array(EqualizerState.presets.keys.sorted()), id: \.self) { name in
                            Button { store.eq.applyPreset(name); store.applyEQ() } label: {
                                Text(name).font(.system(size: 12))
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(store.eq.preset == name ? primary : Color.white)
                                    .cornerRadius(14)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(0..<EqualizerState.bands, id: \.self) { i in
                        VStack {
                            Text(String(format: "%.0f", store.eq.gains[i])).font(.system(size: 9))
                            Slider(value: Binding(get: { store.eq.gains[i] },
                                                  set: { store.eq.gains[i] = $0; store.eq.active = true }),
                                   in: -12...12)
                                .rotationEffect(.degrees(-90))
                                .frame(width: 96, height: 30)
                            Text("\(Int(EqualizerState.freqs[i]))").font(.system(size: 8))
                        }.frame(width: 34)
                    }
                }.frame(height: 280)
                HStack {
                    Text("前置增益").font(.system(size: 13))
                    Slider(value: $store.eq.preampDb, in: -12...12)
                    Text(String(format: "%.1f dB", store.eq.preampDb)).font(.system(size: 12))
                }
                HStack {
                    Button("重置平直") { store.eq = EqualizerState(); store.applyEQ() }
                    Spacer()
                    Button("应用") { store.applyEQ(); store.showingEQ = false }
                }
            }.padding(16).background(background)
        }
    }

    private var queueView: some View {
        NavigationStack {
            List {
                ForEach(Array(store.queue.tracks.enumerated()), id: \.offset) { idx, t in
                    HStack {
                        if idx == store.queue.index {
                            Image(systemName: "play.fill").foregroundColor(deep)
                        }
                        VStack(alignment: .leading) {
                            Text(t.title).font(.system(size: 14))
                            Text(t.artist).font(.system(size: 11)).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button { store.removeFromQueue(idx) } label: {
                            Image(systemName: "trash").foregroundColor(.secondary)
                        }.buttonStyle(.borderless)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { store.play(t, from: store.queue.tracks) }
                }
            }
            .navigationTitle("播放列表")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { store.showingQueue = false }
                }
            }
        }
    }

    private var aboutView: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // 关于页不含品牌介绍段落；版本与无损格式在此展示
                    Text("忆芊 \(appVersionString)\n无损直解：FLAC · APE · ALAC · WAV · AIFF")
                        .font(.system(size: 14, weight: .medium))
                    Text("播放器功能").font(.system(size: 16, weight: .bold))
                    ForEach(aboutFeatures, id: \.self) { Text($0).font(.system(size: 13)) }
                }.padding(16)
            }.background(background)
            .navigationTitle("关于忆芊")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showingAbout = false }
                }
            }
        }
    }

    private var appVersionString: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    private var aboutFeatures: [String] {
        [
            "1. 无损直解：FLAC / ALAC / WAV / AIFF，最高 24bit / 192kHz",
            "2. DSP / EQ：18 段均衡器与前置增益，支持预设与自定义",
            "3. 歌词：本地 LRC 与在线搜索下载，默认两行显示，可选卡拉OK模式",
            "4. 实时频谱：40 段对数频段，由实际音频输出 PCM 驱动",
            "5. 黑胶唱片封面：播放时匀速旋转，暂停停在当前角度",
            "6. 播放控制：音量调节、断点续播、顺序 / 单曲循环 / 随机、播放列表弹窗",
            "7. 曲库管理：本地扫描与缓存、导入本地音乐、个人中心与皮肤管理",
            "8. 分享与云连接：分享忆芊播放器；登录后可连接 FTP、WebDAV 网盘"
        ]
    }

    private var skinView: some View {
        NavigationStack {
            List {
                ForEach(SkinPalette.presets) { p in
                    Button { store.selectSkin(p) } label: {
                        HStack {
                            Circle().fill(Color(hex: p.primary)).frame(width: 28, height: 28)
                            Text(p.name).foregroundColor(.primary)
                            Spacer()
                            if store.skin.id == p.id { Image(systemName: "checkmark").foregroundColor(deep) }
                        }
                    }.buttonStyle(.plain)
                }
                Button { showingSkinImageImporter = true } label: {
                    Label("上传背景图片", systemImage: "photo")
                }
                if store.customBgImage != nil {
                    Button { store.clearCustomBackground() } label: {
                        Label("恢复渐变背景", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle("皮肤管理")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { showingSkin = false } }
            }
            .fileImporter(isPresented: $showingSkinImageImporter, allowedContentTypes: [.image]) { result in
                if case .success(let url) = result {
                    let accessing = url.startAccessingSecurityScopedResource()
                    if let data = try? Data(contentsOf: url) {
                        store.setCustomBackground(data)
                    }
                    if accessing { url.stopAccessingSecurityScopedResource() }
                }
            }
        }
    }

    private var loginView: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Text("登录后可设置 FTP、网盘连接并同步曲库，不获取额外用户信息。")
                    .font(.system(size: 13)).foregroundColor(.secondary)
                ForEach([("qq", "QQ 登录"), ("wechat", "微信登录"), ("local", "本地体验登录")], id: \.0) { key, title in
                    Button(title) {
                        store.login(provider: key)
                        showingLogin = false
                    }
                    .frame(maxWidth: .infinity).padding()
                    .background(primary).cornerRadius(12)
                }
                if store.loggedIn {
                    Button("退出登录") { store.logout(); showingLogin = false }
                        .foregroundColor(.red)
                }
                Spacer()
            }.padding(16).background(background)
            .navigationTitle("授权登录")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { showingLogin = false } }
            }
        }
    }

    private var settingsView: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Toggle("显示实时频谱", isOn: $store.showSpectrum)
                Toggle("卡拉OK逐字渐变歌词", isOn: Binding(get: { store.ktv },
                                                    set: { _ in store.toggleKtv() }))
                HStack {
                    Text("播放模式")
                    Spacer()
                    Picker("", selection: Binding(get: { store.queue.mode },
                                                  set: { store.setPlayMode($0) })) {
                        ForEach(PlayMode.allCases, id: \.self) { Text($0.label).tag($0) }
                    }.pickerStyle(.segmented).frame(maxWidth: 240)
                }
                Button("独立 DSP / EQ 弹窗") { showingSettings = false; store.showingEQ = true }
                Spacer()
            }.padding(16).background(background)
            .navigationTitle("播放设置")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { showingSettings = false } }
            }
        }
    }

    private var fileImporter: some View {
        FileImporterRepresentable { urls in
            store.importFiles(urls)
            showingFileImporter = false
        }
    }

    private func shareApp() {
        #if os(iOS)
        let vc = UIActivityViewController(activityItems: [ShareText.app], applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            root.present(vc, animated: true)
        }
        #else
        let picker = NSSharingServicePicker(items: [ShareText.app])
        if let window = NSApp.keyWindow, let anchor = window.contentView {
            picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
        }
        #endif
    }
}

/// 音频文件内嵌封面（ID3 APIC / MP4 covr 等由 AVFoundation 解析）
private struct EmbeddedCoverView: View {
    let data: Data
    var body: some View {
        #if os(iOS)
        if let img = UIImage(data: data) {
            Image(uiImage: img).resizable().scaledToFill()
        }
        #elseif os(macOS)
        if let img = NSImage(data: data) {
            Image(nsImage: img).resizable().scaledToFill()
        }
        #endif
    }
}

/// 40 段实时频谱：皮肤配置底 + 蓝紫柱 + 柱顶紫渐变 + 淡黑峰值尖线，四端统一
private struct SpectrumBarsView: View {
    let bands: [Float]
    let skin: SkinPalette
    let hasBackgroundImage: Bool

    private var bg: Color { Color(hex: SpectrumColors.surface(skin, hasBackgroundImage: hasBackgroundImage)) }
    private var bar: Color { Color(hex: SpectrumColors.bar) }
    private var top: Color { Color(hex: SpectrumColors.top) }
    private var peak: Color { Color(hex: SpectrumColors.peak) }

    var body: some View {
        GeometryReader { geo in
            let slot = geo.size.width / CGFloat(SpectrumAnalyzer.bands)
            ZStack(alignment: .top) {
                bg
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(0..<SpectrumAnalyzer.bands, id: \.self) { k in
                        let level = k < bands.count ? CGFloat(max(0, min(1, bands[k]))) : 0
                        let barH = max(1.5, level * (geo.size.height - 4))
                        let bandH = min(barH, 18)
                        let barW = max(1.5, slot * 0.66)
                        ZStack(alignment: .bottom) {
                            Rectangle()
                                .fill(bar)
                                .frame(width: barW, height: barH)
                            Rectangle()
                                .fill(LinearGradient(colors: [top, bar],
                                                     startPoint: .top, endPoint: .bottom))
                                .frame(width: barW, height: bandH)
                                .offset(y: -(barH - bandH))
                            Rectangle()
                                .fill(peak)
                                .frame(width: barW, height: 1.2)
                                .offset(y: -(barH + 1))
                                .opacity(level > 0.02 ? 1 : 0)
                        }
                        .frame(width: slot, height: geo.size.height, alignment: .bottom)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// 跨平台文件选择器（iOS / macOS）
private struct FileImporterRepresentable: View {
    let onPick: ([URL]) -> Void
    #if os(iOS)
    @State private var showing = true
    var body: some View {
        Color.clear.onAppear { showing = true }
            .sheet(isPresented: $showing) {
                DocumentPickerView(onPick: onPick)
            }
    }
    #else
    var body: some View {
        Color.clear.onAppear {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = false
            panel.allowedContentTypes = [.audio]
            if panel.runModal() == .OK { onPick(panel.urls) }
        }
    }
    #endif
}

#if os(iOS)
private struct DocumentPickerView: UIViewControllerRepresentable {
    let onPick: ([URL]) -> Void
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: [.audio], asCopy: true)
        vc.allowsMultipleSelection = true
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        init(onPick: @escaping ([URL]) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }
    }
}
#endif

/// 六边形 + 中心圆环的设置图标（与 Android / Windows / HarmonyOS 统一）
private struct HexSettingsIcon: View {
    var body: some View {
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: 12, y: 2.2))
                p.addLine(to: CGPoint(x: 20.2, y: 7.1))
                p.addLine(to: CGPoint(x: 20.2, y: 16.9))
                p.addLine(to: CGPoint(x: 12, y: 21.8))
                p.addLine(to: CGPoint(x: 3.8, y: 16.9))
                p.addLine(to: CGPoint(x: 3.8, y: 7.1))
                p.closeSubpath()
            }
            .stroke(lineWidth: 1.7)
            Circle().stroke(lineWidth: 1.7).frame(width: 7.6, height: 7.6)
            Circle().fill().frame(width: 1.8, height: 1.8)
        }
        .aspectRatio(contentMode: .fit)
    }
}

/// 唱臂：右上角转轴 + 银色唱杆 + 唱头，随播放进度 0→1 顺时针摆动 0°→18°，唱头从外圈扫向内圈
private struct TonearmOverlay: View {
    let progress: CGFloat
    let playing: Bool

    var body: some View {
        let w: CGFloat = 96
        let h: CGFloat = 220
        let pivot = CGPoint(x: w * 0.62, y: h * 0.13)
        let head = CGPoint(x: w * (playing ? 0.34 : 0.42), y: h * 0.84)
        let arm = Path { p in
            p.move(to: pivot)
            p.addLine(to: CGPoint(x: pivot.x, y: h * 0.52))
            p.addQuadCurve(to: head, control: CGPoint(x: pivot.x, y: h * 0.70))
        }
        return ZStack {
            arm.stroke(Color(hex: 0xB9C3D1), lineWidth: 5)
            arm.stroke(Color.white.opacity(0.6), lineWidth: 1.4)
            Circle().fill(Color(hex: 0x9AA6B7)).frame(width: 18, height: 18).position(head)
            Circle().fill(Color(hex: 0xE9EEF5)).frame(width: 10, height: 10).position(head)
            Circle().fill(Color(hex: 0xD5DCE7)).frame(width: 32, height: 32).position(pivot)
            Circle().fill(Color(hex: 0xE7ECF3)).frame(width: 14, height: 14).position(pivot)
        }
        .frame(width: w, height: h)
        .rotationEffect(.degrees(Double(progress) * 18.0), anchor: UnitPoint(x: 0.62, y: 0.13))
    }
}

extension Color {
    init(hex: UInt32) {
        let alpha = hex > 0xFFFFFF ? Double((hex >> 24) & 0xFF) / 255 : 1.0
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}
