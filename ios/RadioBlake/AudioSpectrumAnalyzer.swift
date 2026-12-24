import Accelerate
import AVFoundation
import Foundation

/// Thread-confined worker that reads short PCM windows from the active audio file
/// and computes real log-spaced FFT magnitude bands via Accelerate (vDSP).
private final class FFTWorker {
    private let queue = DispatchQueue(label: "com.radioblake.fft", qos: .userInteractive)
    private let fftSize = 1024
    private let log2n: vDSP_Length = 10
    private let halfN = 512
    private let bandCount = 24

    private var fftSetup: FFTSetup?
    private var window: [Float]
    private var audioFile: AVAudioFile?
    private var sampleRate: Double = 44100
    private var totalFrames: AVAudioFramePosition = 0
    private var channelCount: Int = 1

    init() {
        self.fftSetup = vDSP_create_fftsetup(10, FFTRadix(kFFTRadix2))
        var win = [Float](repeating: 0, count: 1024)
        vDSP_hann_window(&win, vDSP_Length(1024), Int32(vDSP_HANN_NORM))
        self.window = win
    }

    deinit {
        if let setup = fftSetup {
            vDSP_destroy_fftsetup(setup)
        }
    }

    func load(url: URL?) {
        queue.async { [weak self] in
            guard let self else { return }
            guard let url else {
                self.audioFile = nil
                self.totalFrames = 0
                return
            }
            do {
                let file = try AVAudioFile(forReading: url)
                self.audioFile = file
                self.sampleRate = max(8000, file.processingFormat.sampleRate)
                self.totalFrames = file.length
                self.channelCount = Int(max(1, file.processingFormat.channelCount))
            } catch {
                // Containers without direct AVAudioFile decoding cleanly fall back to flat solid wordmark.
                self.audioFile = nil
                self.totalFrames = 0
            }
        }
    }

    func analyze(at seconds: TimeInterval, completion: @escaping ([Float]) -> Void) {
        queue.async { [weak self] in
            guard let self,
                  let file = self.audioFile,
                  let setup = self.fftSetup,
                  self.totalFrames > AVAudioFramePosition(self.fftSize),
                  seconds.isFinite,
                  seconds >= 0 else {
                return
            }

            let target = AVAudioFramePosition(seconds * self.sampleRate)
            let maxStart = max(0, self.totalFrames - AVAudioFramePosition(self.fftSize))
            let startFrame = min(max(0, target), maxStart)

            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat,
                frameCapacity: AVAudioFrameCount(self.fftSize)
            ) else {
                return
            }

            do {
                file.framePosition = startFrame
                try file.read(into: buffer, frameCount: AVAudioFrameCount(self.fftSize))
            } catch {
                return
            }

            let frameLen = Int(buffer.frameLength)
            guard frameLen >= 64, let floatChannels = buffer.floatChannelData else { return }

            // Mix down to mono float buffer (zero-padded if near end of track)
            var mono = [Float](repeating: 0, count: self.fftSize)
            let chCount = min(self.channelCount, Int(buffer.format.channelCount))
            let scale = 1.0 / Float(max(1, chCount))
            for ch in 0..<chCount {
                let ptr = floatChannels[ch]
                for i in 0..<min(frameLen, self.fftSize) {
                    mono[i] += ptr[i] * scale
                }
            }

            // Apply Hann window
            var windowed = [Float](repeating: 0, count: self.fftSize)
            vDSP_vmul(mono, 1, self.window, 1, &windowed, 1, vDSP_Length(self.fftSize))

            // Forward real-to-complex FFT
            var real = [Float](repeating: 0, count: self.halfN)
            var imag = [Float](repeating: 0, count: self.halfN)
            var power = [Float](repeating: 0, count: self.halfN)

            real.withUnsafeMutableBufferPointer { realBuf in
                imag.withUnsafeMutableBufferPointer { imagBuf in
                    var split = DSPSplitComplex(realp: realBuf.baseAddress!, imagp: imagBuf.baseAddress!)
                    windowed.withUnsafeBufferPointer { winBuf in
                        winBuf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: self.halfN) { complexPtr in
                            vDSP_ctoz(complexPtr, 2, &split, 1, vDSP_Length(self.halfN))
                        }
                    }
                    vDSP_fft_zrip(setup, &split, 1, self.log2n, FFTDirection(FFT_FORWARD))
                    vDSP_zvmags(&split, 1, &power, 1, vDSP_Length(self.halfN))
                }
            }

            // Convert power to perceptual log-spaced bands (bass -> mids -> treble)
            var bands = [Float](repeating: 0, count: self.bandCount)
            let minBin = 2
            let maxBin = min(self.halfN - 1, 220)
            let logMin = logf(Float(minBin))
            let logMax = logf(Float(maxBin))

            for b in 0..<self.bandCount {
                let f0 = Float(b) / Float(self.bandCount)
                let f1 = Float(b + 1) / Float(self.bandCount)
                let startBin = max(minBin, Int(expf(logMin + (logMax - logMin) * f0)))
                let endBin = min(maxBin, max(startBin + 1, Int(expf(logMin + (logMax - logMin) * f1))))

                var sum: Float = 0
                for idx in startBin..<endBin {
                    sum += sqrtf(max(0, power[idx]))
                }
                let avg = sum / Float(max(1, endBin - startBin))
                // Gentle perceptual compression matching visual feel of Web Audio byte frequency data
                let db = 20.0 * log10f(max(1e-5, avg / Float(self.fftSize) * 14.0))
                let normalized = max(0, min(1, (db + 42.0) / 38.0))
                bands[b] = normalized
            }

            DispatchQueue.main.async {
                completion(bands)
            }
        }
    }
}

@MainActor
final class AudioSpectrumAnalyzer: ObservableObject {
    static let wordChars: [Character] = Array("RADIO BLAKE")
    static let sideCount = 14

    @Published var letterLevels: [Double] = Array(repeating: 0, count: 11)
    @Published var sideLevels: [Double] = Array(repeating: 0, count: 14)

    private let worker = FFTWorker()
    private var timer: Timer?
    private var timeProvider: (() -> TimeInterval)?

    func load(url: URL?, isVideo: Bool) {
        if isVideo {
            worker.load(url: nil)
            reset()
        } else {
            worker.load(url: url)
        }
    }

    func start(timeProvider: @escaping () -> TimeInterval) {
        self.timeProvider = timeProvider
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        reset()
    }

    func reset() {
        letterLevels = Array(repeating: 0, count: Self.wordChars.count)
        sideLevels = Array(repeating: 0, count: Self.sideCount)
    }

    private func tick() {
        guard let timeProvider else { return }
        let t = timeProvider()
        worker.analyze(at: t) { [weak self] bands in
            guard let self, self.timer != nil else { return }
            self.applyBands(bands)
        }
    }

    private func applyBands(_ bands: [Float]) {
        guard !bands.isEmpty else { return }

        // Map low -> mid -> high bins across each character of "RADIO BLAKE"
        var nextLetters = letterLevels
        for i in 0..<nextLetters.count {
            let bin = min(bands.count - 1, Int((Double(i) / Double(nextLetters.count)) * Double(bands.count - 2)))
            let raw = Double(0.55 * bands[bin] + 0.45 * bands[min(bands.count - 1, bin + 1)])
            let prev = nextLetters[i]
            let coeff = raw > prev ? 0.56 : 0.20
            nextLetters[i] = prev + (raw - prev) * coeff
        }
        letterLevels = nextLetters

        // Mirrored acoustic wing bars (inner edge = bass, outer edge = treble)
        var nextSide = sideLevels
        for i in 0..<nextSide.count {
            let ratio = pow(Double(i) / Double(max(1, nextSide.count - 1)), 1.15)
            let bin = min(bands.count - 1, Int(ratio * Double(bands.count - 1)))
            let raw = Double(bands[bin])
            let prev = nextSide[i]
            let coeff = raw > prev ? 0.55 : 0.18
            nextSide[i] = prev + (raw - prev) * coeff
        }
        sideLevels = nextSide
    }
}
