import Foundation

/// 音频格式识别与解码能力说明（iOS / macOS 共用）
public struct AudioFormatInfo: Equatable {
    public let ext: String
    public let label: String
    public let lossless: Bool
    public let playable: Bool
    public let decoder: String

    public init(ext: String, label: String, lossless: Bool, playable: Bool, decoder: String) {
        self.ext = ext
        self.label = label
        self.lossless = lossless
        self.playable = playable
        self.decoder = decoder
    }
}

public enum AudioFormat {
    /// CoreAudio / AVFoundation 原生支持（无需转码，保持源文件精度）
    public static let nativeLossless: Set<String> = ["flac", "m4a", "wav", "aiff", "aif", "aifc", "alac", "caf"]
    /// 识别为无损，但 Apple 平台无系统原生解码器；接入 FFmpeg 静态库后可启用软解
    public static let externalLossless: Set<String> = ["ape", "wv", "tta", "tak", "dsf", "dff"]
    public static let nativeLossy: Set<String> = ["mp3", "aac", "m4a", "m4b", "ogg", "opus", "wma"]

    public static func detect(url: URL) -> AudioFormatInfo {
        detect(name: url.lastPathComponent)
    }

    public static func detect(name: String) -> AudioFormatInfo {
        let ext = (name as NSString).pathExtension.lowercased()
        if nativeLossless.contains(ext) {
            return AudioFormatInfo(ext: ext, label: ext.uppercased(), lossless: true,
                                   playable: true, decoder: "CoreAudio 原生无损直解")
        }
        if externalLossless.contains(ext) {
            return AudioFormatInfo(ext: ext, label: ext.uppercased(), lossless: true,
                                   playable: false, decoder: "需接入 FFmpeg 静态库软解")
        }
        if nativeLossy.contains(ext) {
            return AudioFormatInfo(ext: ext, label: ext.uppercased(), lossless: false,
                                   playable: true, decoder: "CoreAudio 原生解码")
        }
        return AudioFormatInfo(ext: ext.isEmpty ? "unknown" : ext, label: ext.uppercased(),
                               lossless: false, playable: false, decoder: "不支持的音频格式")
    }
}
