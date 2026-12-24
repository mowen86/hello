import AVFoundation
import Foundation

/// 忆芊播放器音频引擎（iOS / macOS 共用）：
/// AVAudioEngine + AVAudioPlayerNode 分块流式读取，避免整首无损文件一次性进内存；
/// 18 段 AVAudioUnitEQ 挂在输出链；mainMixerNode installTap 旁路真实 PCM 给 40 段频谱。
public final class YiQianAudioEngine {
    public weak var delegate: YiQianAudioEngineDelegate?
    public private(set) var isPlaying = false
    public private(set) var currentURL: URL?
    public private(set) var duration: TimeInterval = 0
    public var equalizer = EqualizerState()
    public var volume: Float = 1.0 { didSet { player.volume = volume } }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let eqNode = AVAudioUnitEQ(numberOfBands: EqualizerState.bands)
    private var file: AVAudioFile?
    private var readFrame: AVAudioFramePosition = 0
    private var playedFrames: AVAudioFramePosition = 0
    private var generation = 0
    private var pendingBuffers = 0
    private var spectrum: SpectrumAnalyzer?
    private var tapInstalled = false

    public init() {
        engine.attach(player)
        engine.attach(eqNode)
        engine.connect(player, to: eqNode, format: nil)
        engine.connect(eqNode, to: engine.mainMixerNode, format: nil)
        configureEQ()
        installTapIfNeeded()
        try? engine.start()
    }

    public var spectrumBands: [Float] {
        spectrum?.bands() ?? Array(repeating: 0, count: SpectrumAnalyzer.bands)
    }

    public var currentTime: TimeInterval {
        guard let rate = file?.processingFormat.sampleRate, rate > 0 else { return 0 }
        return TimeInterval(playedFrames) / rate
    }

    public func configureEQ() {
        for (i, band) in eqNode.bands.enumerated() {
            band.filterType = .parametric
            band.frequency = Float(EqualizerState.freqs[i])
            band.bandwidth = 0.707
            band.gain = equalizer.active ? equalizer.gains[i] : 0
            band.bypass = !equalizer.active
        }
    }

    private func installTapIfNeeded() {
        guard !tapInstalled else { return }
        let format = engine.mainMixerNode.outputFormat(forBus: 0)
        spectrum = SpectrumAnalyzer(sampleRate: Int(format.sampleRate))
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            guard let self = self, self.isPlaying else { return }
            guard let channelData = buffer.floatChannelData else { return }
            let frames = Int(buffer.frameLength)
            let ch = Int(buffer.format.channelCount)
            var mono = [Float](repeating: 0, count: frames)
            for f in 0..<frames {
                var sum: Float = 0
                for c in 0..<ch { sum += channelData[c][f] }
                mono[f] = sum / Float(max(1, ch))
            }
            self.spectrum?.feed(mono)
        }
        tapInstalled = true
    }

    public func load(url: URL) -> Bool {
        let info = AudioFormat.detect(url: url)
        guard info.playable else { return false }
        do {
            let f = try AVAudioFile(forReading: url)
            stop()
            file = f
            currentURL = url
            readFrame = 0
            playedFrames = 0
            duration = Double(f.length) / f.processingFormat.sampleRate
            player.volume = volume
            spectrum?.reset()
            return true
        } catch {
            return false
        }
    }

    public func play() {
        guard file != nil else { return }
        if !engine.isRunning { try? engine.start() }
        if isPlaying { return }
        isPlaying = true
        generation += 1
        scheduleNext(generation)
        player.play()
    }

    public func pause() {
        isPlaying = false
        generation += 1
        pendingBuffers = 0
        player.pause()
        player.reset()
        spectrum?.reset()
    }

    public func stop() {
        isPlaying = false
        generation += 1
        pendingBuffers = 0
        player.stop()
        player.reset()
        spectrum?.reset()
        readFrame = 0
        playedFrames = 0
    }

    public func seek(to seconds: TimeInterval) {
        guard let f = file else { return }
        let rate = f.processingFormat.sampleRate
        let target = min(max(0, Int64(seconds * rate)), f.length)
        let wasPlaying = isPlaying
        stop()
        readFrame = target
        playedFrames = target
        if wasPlaying { play() }
    }

    /// 流水线预排最多 3 块（每块 8192 帧），实现无缝流式播放且内存占用恒定。
    private func scheduleNext(_ gen: Int) {
        guard isPlaying, generation == gen, let f = file else { return }
        while pendingBuffers < 3 {
            let remaining = f.length - readFrame
            if remaining <= 0 { break }
            let chunk = AVAudioFrameCount(min(remaining, 8192))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: chunk) else { break }
            do {
                try f.read(into: buffer, frameCount: chunk)
                readFrame += Int64(buffer.frameLength)
                let thisFrames = buffer.frameLength
                pendingBuffers += 1
                player.scheduleBuffer(buffer) { [weak self] in
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        self.pendingBuffers = max(0, self.pendingBuffers - 1)
                        guard self.isPlaying, self.generation == gen else { return }
                        self.playedFrames += Int64(thisFrames)
                        self.delegate?.audioEngineDidUpdate(self)
                        if self.pendingBuffers == 0 && self.readFrame >= (self.file?.length ?? 0) {
                            self.isPlaying = false
                            self.delegate?.audioEngineDidFinish(self)
                        } else {
                            self.scheduleNext(gen)
                        }
                    }
                }
            } catch {
                isPlaying = false
                break
            }
        }
    }

    deinit {
        if tapInstalled { engine.mainMixerNode.removeTap(onBus: 0) }
        engine.stop()
    }
}

public protocol YiQianAudioEngineDelegate: AnyObject {
    func audioEngineDidUpdate(_ engine: YiQianAudioEngine)
    func audioEngineDidFinish(_ engine: YiQianAudioEngine)
}
