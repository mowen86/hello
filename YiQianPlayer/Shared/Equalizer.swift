import Foundation

/// 18 段 DSP / EQ（与 Foobar2000 .feq 预设频段一致）
public struct EqualizerState: Equatable {
    public static let bands = 18
    public static let freqs: [Double] = [55, 77, 110, 156, 220, 311, 440, 622, 880,
                                         1245, 1760, 2500, 3520, 5000, 7040, 10000, 14000, 20000]
    public var gains: [Float]
    public var preampDb: Float
    public var preset: String
    public var active: Bool

    public init(gains: [Float]? = nil, preampDb: Float = 0, preset: String = "平直", active: Bool = false) {
        self.gains = gains ?? Array(repeating: 0, count: EqualizerState.bands)
        self.preampDb = preampDb
        self.preset = preset
        self.active = active
    }

    /// 峰值 biquad 系数（供 AudioUnit / 自定义 DSP 使用）
    public func coefficients(for freq: Double, sampleRate: Double) -> (b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        let fs = max(8000, sampleRate)
        let f = min(freq, fs * 0.45)
        let A = pow(10.0, Double(preampDb) / 40.0)
        let w0 = 2.0 * Double.pi * f / fs
        let alpha = sin(w0) / (2.0 * 0.707)
        let a0 = 1.0 + alpha / A
        return ((1.0 + alpha * A) / a0,
                (-2.0 * cos(w0)) / a0,
                (1.0 - alpha * A) / a0,
                (-2.0 * cos(w0)) / a0,
                (1.0 - alpha / A) / a0)
    }

    public static let presets: [String: [Float]] = [
        "平直": Array(repeating: 0, count: bands),
        "流行": [0, 1, 2, 3, 3, 2, 0, -1, -1, 0, 1, 2, 3, 3, 2, 1, 0, -1],
        "古典": [4, 3, 2, 1, 0, 0, 0, 0, 0, 1, 2, 3, 3, 2, 1, 1, 0, -1],
        "爵士": [3, 2, 1, 1, 0, 0, 1, 1, 1, 1, 1, 2, 2, 1, 0, 0, -1, -1],
        "人声": [-2, -1, 0, 1, 2, 3, 4, 4, 3, 2, 1, 0, 0, 1, 1, 0, -1, -2],
        "低音增强": [6, 5, 4, 3, 2, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    ]

    public mutating func applyPreset(_ name: String) {
        if let g = EqualizerState.presets[name] {
            gains = g
            preset = name
            active = name != "平直"
        }
    }
}
