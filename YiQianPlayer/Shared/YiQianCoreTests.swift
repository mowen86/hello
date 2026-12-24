import XCTest
@testable import YiQianPlayer

/// 忆芊播放器 Apple 核心逻辑单元测试（iOS / macOS 共用）
final class YiQianCoreTests: XCTestCase {
    func testLosslessFormatDetection() {
        XCTAssertTrue(AudioFormat.detect(name: "陈慧娴 - 千千阕歌.flac").lossless)
        XCTAssertTrue(AudioFormat.detect(name: "陈慧娴 - 千千阕歌.flac").playable)
        XCTAssertTrue(AudioFormat.detect(name: "test.ape").lossless)
        XCTAssertFalse(AudioFormat.detect(name: "test.ape").playable)
        XCTAssertFalse(AudioFormat.detect(name: "test.xyz").playable)
    }

    func testLrcParseAndTwoLineWindow() {
        let lrc = "[00:01.00]第一句\n[00:03.50]第二句\n[00:06.00]第三句"
        let lines = Lyrics.parse(lrc)
        XCTAssertEqual(lines.count, 3)
        let win = Lyrics.window(lines, at: 3600)
        XCTAssertEqual(win.count, 2)
        XCTAssertEqual(win[0].text, "第二句")
        XCTAssertEqual(win[1].text, "第三句")
        let p = Lyrics.ktvProgress(lines, at: 4750)
        XCTAssertGreaterThan(p, 0.4)
        XCTAssertLessThan(p, 0.6)
    }

    func testEqualizerPresets() {
        var eq = EqualizerState()
        eq.applyPreset("低音增强")
        XCTAssertEqual(eq.gains.count, 18)
        XCTAssertEqual(eq.gains[0], 6)
        XCTAssertTrue(eq.active)
        let c = eq.coefficients(for: 100, sampleRate: 44100)
        XCTAssertTrue(c.b0.isFinite && c.a1.isFinite)
    }

    func testSpectrumDetects1kHz() {
        let analyzer = SpectrumAnalyzer(sampleRate: 44100)
        var mono: [Float] = []
        for i in 0..<4096 {
            mono.append(Float(sin(2.0 * Double.pi * 1000.0 * Double(i) / 44100.0)) * 0.9)
        }
        XCTAssertTrue(analyzer.feed(mono))
        let bands = analyzer.bands()
        XCTAssertEqual(bands.count, 40)
        XCTAssertGreaterThan(bands.max() ?? 0, 0.05)
    }

    func testSpectrumColorsFollowSkin() {
        let sky = SkinPalette.presets[0]
        let bg = SpectrumColors.background(sky)
        XCTAssertEqual(bg, sky.background)
        XCTAssertEqual(bg, 0xFFFBF5)
        XCTAssertEqual(SpectrumColors.bar, 0x6C5CE7)
        XCTAssertEqual(SpectrumColors.top, 0xA855F7)
        XCTAssertEqual(SpectrumColors.peak, 0x66222222)
        XCTAssertEqual(SpectrumColors.line, 0x996C5CE7)
        XCTAssertNotEqual(bg, SpectrumColors.background(SkinPalette.presets[2]))
    }

    func testPlaybackQueueAndDemoDelete() {
        var q = PlaybackQueue()
        let t1 = Track(url: URL(fileURLWithPath: "/music/a.flac"))
        let t2 = Track(url: URL(fileURLWithPath: "/music/b.wav"))
        q.set([t1, t2])
        XCTAssertEqual(q.current?.url, t1.url)
        XCTAssertEqual(q.next()?.url, t2.url)
        q.remove(at: 1)
        XCTAssertEqual(q.current?.url, t1.url)
        XCTAssertEqual(q.size(), 1)
    }
}
