import AVFoundation
import Foundation

@MainActor
final class SpeechPlaybackController: NSObject, AVSpeechSynthesizerDelegate {
    var onStatusChange: ((PlaybackStatus, String?) -> Void)?
    var onParagraphChange: ((Int) -> Void)?
    var onAudioLevelChange: ((Double) -> Void)?
    var onCaptionChange: ((String, Int) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private struct SpeechChunk {
        var text: String
        var paragraphIndex: Int
    }

    private var chunks: [SpeechChunk] = []
    private var currentIndex = 0
    private var rate: Double = 1
    private var speakerId: Int = 0
    private var language = "zh-CN"
    private var voiceIdentifier: String?

    // sherpa-onnx TTS
    private var sherpaTTS: SherpaTTSService?
    private var audioPlayer: AVAudioPlayer?
    private var useSherpa = false

    // Prefetch: queued or generated WAV files keyed by chunk index.
    private enum AudioCacheEntry {
        case pending(Task<URL?, Never>)
        case ready(URL)
    }

    private var audioCache: [Int: AudioCacheEntry] = [:]
    private var synthesisTail: Task<Void, Never>?
    private var synthesisTask: Task<Void, Never>?
    private var captionTask: Task<Void, Never>?
    private var currentPlaybackURL: URL?
    private var playbackGeneration = 0
    // How many chunks to pre-generate ahead while the current chunk is playing.
    private let prefetchAhead = 5

    override init() {
        super.init()
        synthesizer.delegate = self
        sherpaTTS = SherpaTTSService()
    }

    var canResume: Bool {
        if useSherpa {
            return audioPlayer != nil
        }
        return synthesizer.isPaused
    }

    func start(
        paragraphs: [String],
        at index: Int,
        rate: Double,
        language: String,
        speakerId: Int = 0,
        systemVoiceIdentifier: String? = nil,
        forceSystemVoice: Bool = false
    ) {
        stop()
        playbackGeneration += 1
        clearAudioCache()
        self.chunks = makeSpeechChunks(from: paragraphs, startingAt: index)
        currentIndex = 0
        self.rate = rate
        self.speakerId = speakerId
        self.language = language
        voiceIdentifier = validVoiceIdentifier(systemVoiceIdentifier)

        // Prefer sherpa-onnx only when no explicit iOS system voice is selected.
        // If the user assigns an AVSpeechSynthesisVoice, honor that voice exactly.
        useSherpa = sherpaTTS?.isAvailable == true && voiceIdentifier == nil && !forceSystemVoice
        speakCurrent()
    }

    func pause() {
        if useSherpa {
            audioPlayer?.pause()
            onStatusChange?(.paused, nil)
            onAudioLevelChange?(0)
        } else {
            guard synthesizer.isSpeaking else { return }
            synthesizer.pauseSpeaking(at: .word)
            onStatusChange?(.paused, nil)
            onAudioLevelChange?(0)
        }
    }

    func resume() {
        if useSherpa {
            audioPlayer?.play()
            onStatusChange?(.playing, nil)
            onAudioLevelChange?(0.35)
        } else {
            guard synthesizer.isPaused else { return }
            synthesizer.continueSpeaking()
            onStatusChange?(.playing, nil)
            onAudioLevelChange?(0.35)
        }
    }

    func stop() {
        playbackGeneration += 1
        synthesisTask?.cancel()
        synthesisTask = nil
        captionTask?.cancel()
        captionTask = nil
        clearAudioCache()
        audioPlayer?.stop()
        audioPlayer = nil
        synthesizer.stopSpeaking(at: .immediate)
        onAudioLevelChange?(0)
        onCaptionChange?("", 0)
        onStatusChange?(.idle, nil)
    }

    func interrupt() {
        playbackGeneration += 1
        chunks = []
        currentIndex = 0
        voiceIdentifier = nil
        synthesisTask?.cancel()
        synthesisTask = nil
        captionTask?.cancel()
        captionTask = nil
        clearAudioCache()
        audioPlayer?.stop()
        audioPlayer = nil
        synthesizer.stopSpeaking(at: .immediate)
        onAudioLevelChange?(0)
        onCaptionChange?("", 0)
        onStatusChange?(.idle, nil)
    }

    private func speakCurrent() {
        guard !chunks.isEmpty, currentIndex < chunks.count else {
            onStatusChange?(.idle, nil)
            onAudioLevelChange?(0)
            onCaptionChange?("", 0)
            clearAudioCache()
            return
        }

        let chunk = chunks[currentIndex]
        let text = chunk.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            advance()
            return
        }

        configurePlaybackSession()
        onParagraphChange?(chunk.paragraphIndex)
        onAudioLevelChange?(0.35)
        onCaptionChange?(text, 0)

        if useSherpa {
            onStatusChange?(.loading, nil)
            speakWithSherpa(text: text)
        } else {
            onStatusChange?(.playing, nil)
            speakWithSystem(text: text)
        }
    }

    // MARK: - sherpa-onnx Path (with prefetch)

    private func speakWithSherpa(text: String) {
        let idx = currentIndex
        let generation = playbackGeneration

        synthesisTask?.cancel()
        synthesisTask = Task {
            ensureBufferedAudio(from: idx, generation: generation)
            let startedAt = Date()
            let wavURL = await audioURLForPlayback(at: idx, text: text, generation: generation)

            let elapsed = Date().timeIntervalSince(startedAt)
            guard !Task.isCancelled, generation == playbackGeneration else {
                if let wavURL {
                    try? FileManager.default.removeItem(at: wavURL)
                }
                return
            }

            guard let url = wavURL else {
                // Fallback to system voice if sherpa fails
                print("[SpeechPlayback] sherpa-onnx generation failed, falling back to system voice.")
                useSherpa = false
                onStatusChange?(.playing, nil)
                speakWithSystem(text: text)
                return
            }

            do {
                currentPlaybackURL = url
                let player = try AVAudioPlayer(contentsOf: url)
                player.delegate = self
                player.prepareToPlay()
                guard player.duration > 0.1 else {
                    try? FileManager.default.removeItem(at: url)
                    print("[SpeechPlayback] Generated audio is too short, falling back to system voice.")
                    useSherpa = false
                    onStatusChange?(.playing, nil)
                    speakWithSystem(text: text)
                    return
                }

                audioPlayer = player
                let didPlay = player.play()
                guard didPlay else {
                    try? FileManager.default.removeItem(at: url)
                    print("[SpeechPlayback] AVAudioPlayer did not start, falling back to system voice.")
                    useSherpa = false
                    onStatusChange?(.playing, nil)
                    speakWithSystem(text: text)
                    return
                }

                onStatusChange?(.playing, nil)
                startCaptionProgress(text: text, player: player, generation: generation)
                print("[SpeechPlayback] sherpa started sid=\(speakerId), duration=\(player.duration), generationTime=\(elapsed)")

                ensureBufferedAudio(from: idx + 1, generation: generation)
            } catch {
                print("[SpeechPlayback] AVAudioPlayer error: \(error), falling back to system voice.")
                useSherpa = false
                onStatusChange?(.playing, nil)
                speakWithSystem(text: text)
            }
        }
    }

    // MARK: - Prefetch

    /// Queue current and upcoming chunks for local generation. Tasks are chained,
    /// so the shared TTS model is never asked to synthesize multiple chunks at once.
    private func ensureBufferedAudio(from startIndex: Int, generation: Int) {
        guard useSherpa, sherpaTTS != nil else { return }

        let endIndex = min(startIndex + prefetchAhead, chunks.count)
        guard startIndex < endIndex else { return }

        for index in startIndex..<endIndex {
            guard audioCache[index] == nil else { continue }
            let text = chunks[index].text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            audioCache[index] = .pending(makeSynthesisTask(text: text, generation: generation))
        }
    }

    private func makeSynthesisTask(text: String, generation: Int) -> Task<URL?, Never> {
        let previous = synthesisTail
        let speed = Float(min(2.0, max(0.5, rate)))
        let sid = speakerId
        let tts = sherpaTTS

        let task = Task<URL?, Never> {
            await previous?.value
            guard !Task.isCancelled, generation == playbackGeneration else { return nil }
            return await tts?.synthesize(text: text, speed: speed, speakerId: sid)
        }

        synthesisTail = Task {
            _ = await task.value
        }

        return task
    }

    private func audioURLForPlayback(at index: Int, text: String, generation: Int) async -> URL? {
        if let entry = audioCache.removeValue(forKey: index) {
            switch entry {
            case .ready(let url):
                return url
            case .pending(let task):
                return await task.value
            }
        }

        let task = makeSynthesisTask(text: text, generation: generation)
        return await task.value
    }

    /// Remove all cached WAV files and clear the cache dictionary.
    private func clearAudioCache() {
        synthesisTail?.cancel()
        synthesisTail = nil

        let fm = FileManager.default
        if let currentPlaybackURL {
            try? fm.removeItem(at: currentPlaybackURL)
            self.currentPlaybackURL = nil
        }

        for (_, entry) in audioCache {
            switch entry {
            case .pending(let task):
                task.cancel()
            case .ready(let url):
                try? fm.removeItem(at: url)
            }
        }
        audioCache.removeAll()
    }

    private func startCaptionProgress(text: String, player: AVAudioPlayer, generation: Int) {
        captionTask?.cancel()
        captionTask = Task {
            let count = text.count
            guard count > 0, player.duration > 0 else { return }

            while !Task.isCancelled, generation == playbackGeneration, audioPlayer === player {
                let ratio = min(1, max(0, player.currentTime / player.duration))
                onCaptionChange?(text, Int((Double(count) * ratio).rounded()))

                if !player.isPlaying, ratio >= 1 {
                    break
                }

                try? await Task.sleep(nanoseconds: 220_000_000)
            }
        }
    }

    // MARK: - System Voice Path

    private func speakWithSystem(text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = selectedVoice()
        if abs(rate - 1.0) > 0.01 {
            utterance.rate = Float(min(2.0, max(0.5, rate))) * AVSpeechUtteranceDefaultSpeechRate
        }
        synthesizer.speak(utterance)
    }

    private func configurePlaybackSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    private func selectedVoice() -> AVSpeechSynthesisVoice? {
        if let voiceIdentifier,
           let voice = AVSpeechSynthesisVoice(identifier: voiceIdentifier) {
            return voice
        }

        // Pick the best available voice: premium > enhanced > default
        let candidates = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == language }

        if let premium = candidates.first(where: { $0.quality == .premium }) {
            return premium
        }
        if let enhanced = candidates.first(where: { $0.quality == .enhanced }) {
            return enhanced
        }

        return candidates.first
            ?? AVSpeechSynthesisVoice(language: language)
            ?? AVSpeechSynthesisVoice(language: "zh-CN")
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    private func validVoiceIdentifier(_ identifier: String?) -> String? {
        guard let identifier,
              !identifier.hasPrefix("system-"),
              !identifier.hasPrefix("sherpa-"),
              AVSpeechSynthesisVoice(identifier: identifier) != nil else {
            return nil
        }

        return identifier
    }

    private func advance() {
        captionTask?.cancel()
        captionTask = nil

        if let currentPlaybackURL {
            try? FileManager.default.removeItem(at: currentPlaybackURL)
            self.currentPlaybackURL = nil
        }

        audioCache = audioCache.filter { $0.key > currentIndex }
        currentIndex += 1
        speakCurrent()
    }

    private func makeSpeechChunks(from paragraphs: [String], startingAt index: Int) -> [SpeechChunk] {
        let start = min(max(index, 0), max(paragraphs.count - 1, 0))
        let targetCharacters = 520
        let maximumCharacters = 760
        var result: [SpeechChunk] = []
        var buffer = ""
        var bufferStartIndex: Int?

        func flush() {
            let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, let paragraphIndex = bufferStartIndex else { return }
            result.append(SpeechChunk(text: text, paragraphIndex: paragraphIndex))
            buffer = ""
            bufferStartIndex = nil
        }

        for paragraphIndex in start..<paragraphs.count {
            let paragraph = paragraphs[paragraphIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !paragraph.isEmpty else { continue }

            if paragraph.count >= maximumCharacters {
                flush()
                result.append(contentsOf: splitLongParagraph(paragraph, paragraphIndex: paragraphIndex, maximumCharacters: maximumCharacters))
                continue
            }

            if bufferStartIndex == nil {
                bufferStartIndex = paragraphIndex
            }

            let separator = buffer.isEmpty ? "" : "\n"
            let proposedCount = buffer.count + separator.count + paragraph.count
            if !buffer.isEmpty, buffer.count >= targetCharacters || proposedCount > maximumCharacters {
                flush()
                bufferStartIndex = paragraphIndex
                buffer = paragraph
            } else {
                buffer += separator + paragraph
            }
        }

        flush()
        return result
    }

    private func splitLongParagraph(_ paragraph: String, paragraphIndex: Int, maximumCharacters: Int) -> [SpeechChunk] {
        let separators = CharacterSet(charactersIn: "。！？!?；;")
        var result: [SpeechChunk] = []
        var buffer = ""

        for scalar in paragraph.unicodeScalars {
            buffer.unicodeScalars.append(scalar)
            let isSentenceEnd = separators.contains(scalar)
            if buffer.count >= maximumCharacters || (buffer.count >= maximumCharacters / 2 && isSentenceEnd) {
                let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    result.append(SpeechChunk(text: text, paragraphIndex: paragraphIndex))
                }
                buffer = ""
            }
        }

        let remainder = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remainder.isEmpty {
            result.append(SpeechChunk(text: remainder, paragraphIndex: paragraphIndex))
        }

        return result
    }

    // MARK: - AVSpeechSynthesizerDelegate

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            advance()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            onAudioLevelChange?(0)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let speechString = utterance.speechString
        let characterOffset = characterRange.location + characterRange.length

        Task { @MainActor [weak self] in
            guard let self else { return }
            onCaptionChange?(speechString, characterOffset)
            onAudioLevelChange?(0.28 + min(0.52, Double(characterRange.length) / 10.0))
        }
    }
}

// MARK: - AVAudioPlayerDelegate (for sherpa-onnx WAV playback)

extension SpeechPlaybackController: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            advance()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        Task { @MainActor in
            print("[SpeechPlayback] Audio decode error: \(error?.localizedDescription ?? "unknown")")
            advance()
        }
    }
}
