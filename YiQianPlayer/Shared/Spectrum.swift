import Foundation

/// 40 段对数频段实时频谱：Hann 窗 + 基 2 FFT，输入为实际播放输出的单声道 PCM。
/// 暂停或无真实 PCM 时 level 归零，不使用示意波形。
public final class SpectrumAnalyzer {
    public static let bands = 40
    private static let minFreq: Float = 40
    private static let maxFreq: Float = 16000
    private static let floorDb: Float = -60
    private static let ampScale: Float = 3.266

    private let blockSize: Int
    private let sampleRate: Float
    private let window: [Float]
    private let bandStart: [Int]
    private let bandEnd: [Int]
    private var acc: [Float]
    private var accPos = 0
    private var levels: [Float]

    public init(sampleRate: Int, blockSize: Int = 1024) {
        self.sampleRate = Float(max(8000, sampleRate))
        var n = 64
        while n < blockSize { n <<= 1 }
        self.blockSize = n
        var hann = [Float](repeating: 0, count: n)
        let denom = Float(n - 1)
        for i in 0..<n {
            let phase = 2 * Float.pi * Float(i) / denom
            hann[i] = 0.5 - 0.5 * cos(phase)
        }
        self.window = hann
        self.acc = Array(repeating: 0, count: n)
        self.levels = Array(repeating: 0, count: SpectrumAnalyzer.bands)
        var starts = [Int](repeating: 1, count: SpectrumAnalyzer.bands)
        var ends = [Int](repeating: 1, count: SpectrumAnalyzer.bands)
        let lo = SpectrumAnalyzer.minFreq
        let hi = min(SpectrumAnalyzer.maxFreq, self.sampleRate * 0.45)
        for k in 0..<SpectrumAnalyzer.bands {
            let f0 = lo * powf(hi / lo, Float(k) / Float(SpectrumAnalyzer.bands))
            let f1 = lo * powf(hi / lo, Float(k + 1) / Float(SpectrumAnalyzer.bands))
            let b0 = max(1, Int(ceil(f0 * Float(n) / self.sampleRate)))
            let b1 = min(n / 2, max(b0, Int(floor(f1 * Float(n) / self.sampleRate))))
            starts[k] = min(b0, n / 2)
            ends[k] = b1
        }
        self.bandStart = starts
        self.bandEnd = ends
    }

    public func reset() {
        acc = Array(repeating: 0, count: blockSize)
        levels = Array(repeating: 0, count: SpectrumAnalyzer.bands)
        accPos = 0
    }

    @discardableResult
    public func feed(_ mono: [Float]) -> Bool {
        var produced = false
        var i = 0
        while i < mono.count {
            let n = min(mono.count - i, blockSize - accPos)
            for j in 0..<n { acc[accPos + j] = mono[i + j] }
            accPos += n
            i += n
            if accPos == blockSize {
                analyze()
                accPos = 0
                produced = true
            }
        }
        return produced
    }

    public func bands() -> [Float] { levels }

    private func analyze() {
        let n = blockSize
        var re = [Float](repeating: 0, count: n)
        var im = [Float](repeating: 0, count: n)
        for i in 0..<n {
            var r = 0
            var v = i
            for _ in 0..<(Int(log2(Double(n)))) {
                r = (r << 1) | (v & 1)
                v >>= 1
            }
            re[r] = acc[i] * window[i]
        }
        var len = 2
        while len <= n {
            let half = len >> 1
            let step = n / len
            for start in stride(from: 0, to: n, by: len) {
                for j in 0..<half {
                    let t = j * step
                    let wr = Float(cos(2 * Double.pi * Double(t) / Double(n)))
                    let wi = Float(-sin(2 * Double.pi * Double(t) / Double(n)))
                    let a = start + j
                    let b = a + half
                    let tr = re[b] * wr - im[b] * wi
                    let ti = re[b] * wi + im[b] * wr
                    re[b] = re[a] - tr
                    im[b] = im[a] - ti
                    re[a] += tr
                    im[a] += ti
                }
            }
            len <<= 1
        }
        let scale = SpectrumAnalyzer.ampScale / Float(n)
        for k in 0..<SpectrumAnalyzer.bands {
            var power: Float = 0
            for bin in bandStart[k]...bandEnd[k] {
                power += re[bin] * re[bin] + im[bin] * im[bin]
            }
            let amp = sqrt(power) * scale
            let db = 20 * log10(amp + 1e-7)
            let target = min(1, max(0, (db - SpectrumAnalyzer.floorDb) / -SpectrumAnalyzer.floorDb))
            let cur = levels[k]
            levels[k] = target > cur ? cur + (target - cur) * 0.60 : cur * 0.86 + target * 0.14
        }
    }
}

/// 四端统一的频谱配色：蓝紫柱身 #6C5CE7 / 柱顶紫 #A855F7 / 淡黑峰值尖线 #66222222，
/// 底色直接取当前皮肤配置的 background，随换肤实时联动，绝不使用黑色。
public enum SpectrumColors {
    public static let bar: UInt32 = 0x6C5CE7
    public static let top: UInt32 = 0xA855F7
    public static let peak: UInt32 = 0x66222222
    public static let line: UInt32 = 0x996C5CE7

    public static func background(_ skin: SkinPalette) -> UInt32 {
        skin.background
    }

    /// 全局统一底色：与单元格/卡片使用同一设置（自定义图片背景时为半透明浅色磨砂）。
    public static func surface(_ skin: SkinPalette, hasBackgroundImage: Bool) -> UInt32 {
        hasBackgroundImage ? (skin.background | (0xE2 << 24)) : skin.background
    }
}
