import AVFoundation
import Speech

/// Ask Hearth's microphone: transcribes on this device as the person speaks, and hands the question over once they pause.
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

    private static let pause: TimeInterval = 1.2
    private static let patience: TimeInterval = 8

    private(set) var transcript = ""
    private(set) var listening = false
    @ObservationIgnored private var recorder: Recorder?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var heard = Date()
    @ObservationIgnored private var done: ((String) -> Void)?

    func listen(_ done: @escaping (String) -> Void) async throws {
        guard !listening else { return }
        guard await AVAudioApplication.requestRecordPermission() else { throw Failure.microphone }
        try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker])
        try AVAudioSession.sharedInstance().setActive(true)
        let recorder = Recorder()
        self.recorder = recorder
        self.done = done
        transcript = ""
        heard = Date()
        listening = true
        let results: AsyncThrowingStream<String, any Error>
        do { results = try await recorder.start() } catch { finish(sending: false); throw error }
        guard listening, self.recorder === recorder else { return recorder.stop() }
        let started = Date()
        tasks = [
            Task {
                do {
                    for try await text in results where text != transcript {
                        transcript = text
                        heard = Date()
                    }
                } catch {}
                finish(sending: true)
            },
            Task {
                while !Task.isCancelled, listening {
                    try? await Task.sleep(for: .milliseconds(200))
                    let quiet = Date().timeIntervalSince(heard)
                    if transcript.isEmpty ? Date().timeIntervalSince(started) > Self.patience : quiet > Self.pause { finish(sending: true) }
                }
            },
        ]
    }

    /// Sends what was heard so far, if anything.
    func send() { finish(sending: true) }

    func cancel() { finish(sending: false) }

    private func finish(sending: Bool) {
        guard listening else { return }
        listening = false
        recorder?.stop()
        recorder = nil
        tasks.forEach { $0.cancel() }
        tasks = []
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if sending, !text.isEmpty { done?(text) }
        done = nil
    }
}

/// The microphone and the recognizer, off the main actor: SpeechAnalyzer where this device has a SpeechTranscriber model
/// for the language, otherwise SFSpeechRecognizer held to on-device recognition. Each result is the whole transcript so far.
private final class Recorder: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var end: (() -> Void)?

    func start() async throws -> AsyncThrowingStream<String, any Error> {
        if SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current) { return try await analyze(locale) }
        return try await recognize()
    }

    func stop() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        end?()
        end = nil
    }

    private func analyze(_ locale: Locale) async throws -> AsyncThrowingStream<String, any Error> {
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) { try await request.downloadAndInstall() }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let natural = engine.inputNode.outputFormat(forBus: 0)
        let converter = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber], considering: natural).flatMap { AVAudioConverter(from: natural, to: $0) }.map(Converter.init)
        let (audio, input) = AsyncStream<AnalyzerInput>.makeStream()
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: natural) { buffer, _ in
            if let buffer = converter.map({ $0.convert(buffer) }) ?? buffer { input.yield(AnalyzerInput(buffer: buffer)) }
        }
        engine.prepare()
        try engine.start()
        try await analyzer.start(inputSequence: audio)
        end = {
            input.finish()
            Task { await analyzer.cancelAndFinishNow() }
        }
        return AsyncThrowingStream { continuation in
            let reading = Task {
                do {
                    var settled = ""
                    for try await result in transcriber.results {
                        let text = String(result.text.characters)
                        if result.isFinal { settled += text }
                        continuation.yield(result.isFinal ? settled : settled + text)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in reading.cancel() }
        }
    }

    private func recognize() async throws -> AsyncThrowingStream<String, any Error> {
        let allowed = await withCheckedContinuation { continuation in SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) } }
        guard allowed else { throw VoiceInput.Failure.recognition }
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else { throw VoiceInput.Failure.unsupported }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: engine.inputNode.outputFormat(forBus: 0)) { buffer, _ in request.append(buffer) }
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
            end = {
                request.endAudio()
                task.cancel()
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
