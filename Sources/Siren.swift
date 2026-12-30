import AVFoundation

/// Synthesised wail sweeping between 700 and 1500 Hz.
final class Siren {
    private final class Oscillator {
        var phase = 0.0
        var time = 0.0
    }

    private let engine = AVAudioEngine()

    func start() {
        let sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard sampleRate > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        let osc = Oscillator()
        let source = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            for frame in 0..<Int(frameCount) {
                let frequency = 1100 + 400 * sin(2 * .pi * 0.7 * osc.time)
                osc.phase += 2 * .pi * frequency / sampleRate
                if osc.phase > 2 * .pi { osc.phase -= 2 * .pi }
                osc.time += 1 / sampleRate
                let sample: Float = sin(osc.phase) >= 0 ? 0.5 : -0.5
                for buffer in buffers {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample
                }
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        try? engine.start()
    }

    func stop() { engine.stop() }
}

/// Forces the output volume up during an alarm and puts it back afterwards.
final class VolumeOverride {
    private var savedLevel: Int?
    private var wasMuted = false

    func begin() {
        savedLevel = run("output volume of (get volume settings)").flatMap(Int.init)
        wasMuted = run("(output muted of (get volume settings)) as text") == "true"
        push()
    }

    func push() { run("set volume output volume 100 without output muted") }

    func end() {
        guard let level = savedLevel else { return }
        run("set volume output volume \(level) \(wasMuted ? "with" : "without") output muted")
        savedLevel = nil
    }

    @discardableResult
    private func run(_ source: String) -> String? {
        var error: NSDictionary?
        return NSAppleScript(source: source)?.executeAndReturnError(&error).stringValue
    }
}
