import Accelerate
import AVFoundation
import Speech
import Synchronization

/// Ask Hearth's microphone: transcribes on this device as the person speaks, and hands over the recognizer's final
/// transcript once they have been quiet for two seconds after saying something.
@MainActor @Observable
final class VoiceInput {
    enum Failure: LocalizedError {
        case microphone, recognition, unsupported

        var errorDescription: String? {
            switch self {
            case .microphone: "Allow the microphone for Hearth in Settings to ask aloud."
            case .recognition: "Allow speech recognition for Hearth in Settings to ask aloud."
            case .unsupported: "This device cannot transcribe your language on its own yet."
            }
        }
    }

    private static let pause: Duration = .seconds(2)
    private static let patience: Duration = .seconds(8)
    private static let settle: Duration = .milliseconds(1500)

    private(set) var transcript = ""
    private(set) var listening = false
    /// The microphone's loudness while listening, 0…1, gated and smoothed; unobserved, so a view reads it per frame.
    var level: Double { recorder?.level ?? 0 }
    @ObservationIgnored private var recorder: Recorder?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var teardown: Task<Void, Never>?
    @ObservationIgnored private var heard = ContinuousClock.now
    @ObservationIgnored private var done: ((String) -> Void)?
    @ObservationIgnored private var ending = false

    init() {
        DisplayHolds.track(self)
    }

    func listen(_ done: @escaping (String) -> Void) async throws {
        guard !listening else { return }
        await teardown?.value
        guard !listening else { return }
        guard await AVAudioApplication.requestRecordPermission() else { throw Failure.microphone }
        let recorder = Recorder()
        self.recorder = recorder
        self.done = done
        transcript = ""
        ending = false
        listening = true
        let results: AsyncThrowingStream<String, any Error>
        do {
            results = try await recorder.start()
        } catch {
            if self.recorder === recorder { release(recorder) }
            throw error
        }
        guard listening, !ending, self.recorder === recorder else { return await recorder.stop() }
        heard = .now
        let started = ContinuousClock.now
        reading = Task {
            do {
                for try await text in results where text != transcript {
                    transcript = text
                    heard = .now
                }
            } catch {}
            if self.recorder === recorder { end(sending: true) }
        }
        watching = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                if Self.meaningful(transcript) {
                    if ContinuousClock.now - heard > Self.pause { end(sending: true) }
                } else if ContinuousClock.now - started > Self.patience {
                    end(sending: false)
                }
            }
        }
    }

    /// Sends what was heard, once the recognizer has settled its final words.
    func send() { end(sending: true) }

    func cancel() {
        if ending, let recorder {
            done = nil
            reading?.cancel()
            release(recorder)
        } else {
            end(sending: false)
        }
    }

    private static func meaningful(_ text: String) -> Bool { text.contains(where: \.isLetter) }

    private func end(sending: Bool) {
        guard listening, !ending, let recorder else { return }
        ending = true
        watching?.cancel()
        guard sending else {
            reading?.cancel()
            return release(recorder)
        }
        let reading = reading
        teardown = Task {
            await recorder.finishInput()
            let deadline = Task {
                try? await Task.sleep(for: Self.settle)
                reading?.cancel()
            }
            await reading?.value
            deadline.cancel()
            guard self.recorder === recorder else { return }
            let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            let done = done
            release(recorder)
            if Self.meaningful(text) { done?(text) }
        }
    }

    /// Ends listening at once and frees the microphone and the audio session off the main thread; the next `listen` waits for it.
    private func release(_ recorder: Recorder) {
        listening = false
        ending = false
        self.recorder = nil
        reading = nil
        watching?.cancel()
        watching = nil
        done = nil
        let previous = teardown
        teardown = Task {
            await previous?.value
            await recorder.stop()
        }
    }
}

/// The microphone, the audio session and the recognizer, off the main actor: SpeechAnalyzer where this device has a
/// SpeechTranscriber model for the language, otherwise SFSpeechRecognizer held to on-device recognition. Each result is
/// the whole transcript so far.
private final class Recorder: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let meter = Mutex(0.0)
    private var endInput: (() -> Void)?
    private var abandon: (() -> Void)?

    @concurrent func start() async throws -> AsyncThrowingStream<String, any Error> {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker])
            try AVAudioSession.sharedInstance().setActive(true)
            if SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current) { return try await analyze(locale) }
            return try await recognize()
        } catch {
            await stop()
            throw error
        }
    }

    /// Stops the microphone and asks the recognizer for its final words, after which the results end.
    @concurrent func finishInput() async {
        silence()
        endInput?()
        endInput = nil
    }

    @concurrent func stop() async {
        silence()
        endInput = nil
        abandon?()
        abandon = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    var level: Double { meter.withLock { $0 } }

    private func silence() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        meter.withLock { $0 = 0 }
    }

    private func measure(_ buffer: AVAudioPCMBuffer) {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
        let rms = Double(vDSP.rootMeanSquare(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength))))
        let loud = min(1, rms * 4.25)
        let target = loud > 0.04 ? (1 - exp(-3 * (loud - 0.04) / 0.96)) / (1 - exp(-3)) : 0
        let dt = Double(buffer.frameLength) / buffer.format.sampleRate
        meter.withLock { $0 += (target - $0) * (1 - exp(-dt / (target > $0 ? 0.06 : 0.32))) }
    }

    private func analyze(_ locale: Locale) async throws -> AsyncThrowingStream<String, any Error> {
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) { try await request.downloadAndInstall() }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let natural = engine.inputNode.outputFormat(forBus: 0)
        let converter = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber], considering: natural).flatMap { AVAudioConverter(from: natural, to: $0) }.map(Converter.init)
        let (audio, input) = AsyncStream<AnalyzerInput>.makeStream()
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: natural) { buffer, _ in
            self.measure(buffer)
            if let buffer = converter.map({ $0.convert(buffer) }) ?? buffer { input.yield(AnalyzerInput(buffer: buffer)) }
        }
        endInput = {
            input.finish()
            Task { try? await analyzer.finalizeAndFinishThroughEndOfInput() }
        }
        abandon = {
            input.finish()
            Task { await analyzer.cancelAndFinishNow() }
        }
        engine.prepare()
        try engine.start()
        try await analyzer.start(inputSequence: audio)
        return AsyncThrowingStream { continuation in
            let reading = Task {
                do {
                    var settled = ""
                    for try await result in transcriber.results {
                        let text = String(result.text.characters)
                        if result.isFinal { settled = Self.join(settled, text) }
                        continuation.yield(result.isFinal ? settled : Self.join(settled, text))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in reading.cancel() }
        }
    }

    private static func join(_ settled: String, _ next: String) -> String {
        guard let last = settled.last, let first = next.first, !last.isWhitespace, !first.isWhitespace else { return settled + next }
        return settled + " " + next
    }

    private func recognize() async throws -> AsyncThrowingStream<String, any Error> {
        let allowed = await withCheckedContinuation { continuation in SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) } }
        guard allowed else { throw VoiceInput.Failure.recognition }
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else { throw VoiceInput.Failure.unsupported }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: engine.inputNode.outputFormat(forBus: 0)) { buffer, _ in
            self.measure(buffer)
            request.append(buffer)
        }
        engine.prepare()
        try engine.start()
        return AsyncThrowingStream { continuation in
            let task = recognizer.recognitionTask(with: request) { result, error in
                if let result {
                    continuation.yield(result.bestTranscription.formattedString)
                    if result.isFinal { continuation.finish() }
                } else if let error {
                    continuation.finish(throwing: error)
                }
            }
            endInput = { request.endAudio() }
            abandon = {
                request.endAudio()
                task.cancel()
                continuation.finish()
            }
        }
    }
}

/// Resamples the microphone's buffers to the format the analyzer asks for.
private final class Converter: @unchecked Sendable {
    private let converter: AVAudioConverter

    init(_ converter: AVAudioConverter) { self.converter = converter }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1) else { return nil }
        var fed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        return error == nil ? output : nil
    }
}
