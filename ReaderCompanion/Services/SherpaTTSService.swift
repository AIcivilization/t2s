import AVFoundation
import Foundation

/// Local TTS engine powered by sherpa-onnx (Kokoro v1.1 multi-lang).
///
/// - Generation runs on a background thread to avoid blocking the UI.
/// - Returns a temporary WAV file URL that can be played with AVAudioPlayer.
/// - Falls back gracefully if models are missing or generation fails.
@MainActor
final class SherpaTTSService {
    private var tts: SherpaOnnxOfflineTtsWrapper?
    private(set) var isAvailable = false

    init() {
        loadModel()
    }

    // MARK: - Model Loading

    private func loadModel() {
        guard let modelPath = Bundle.main.path(forResource: "model", ofType: "onnx", inDirectory: "SherpaModels"),
              let voicesPath = Bundle.main.path(forResource: "voices", ofType: "bin", inDirectory: "SherpaModels"),
              let tokensPath = Bundle.main.path(forResource: "tokens", ofType: "txt", inDirectory: "SherpaModels")
        else {
            print("[SherpaTTS] Model files not found in bundle, sherpa-onnx TTS disabled.")
            isAvailable = false
            return
        }

        // Kokoro requires espeak-ng-data directory and lexicons
        let dataDir = Bundle.main.path(forResource: "espeak-ng-data", ofType: nil, inDirectory: "SherpaModels") ?? ""

        // Build lexicon paths (Chinese + English)
        let lexiconZh = Bundle.main.path(forResource: "lexicon-zh", ofType: "txt", inDirectory: "SherpaModels") ?? ""
        let lexiconEn = Bundle.main.path(forResource: "lexicon-us-en", ofType: "txt", inDirectory: "SherpaModels") ?? ""
        var lexicon = ""
        let lexicons = [lexiconZh, lexiconEn].filter { !$0.isEmpty }
        if !lexicons.isEmpty {
            lexicon = lexicons.joined(separator: ",")
        }

        // dict directory for Chinese text processing
        let dictDir = Bundle.main.path(forResource: "dict", ofType: nil, inDirectory: "SherpaModels") ?? ""

        // Optional rule FSTs for number/date/phone normalization
        let dateFst = Bundle.main.path(forResource: "date-zh", ofType: "fst", inDirectory: "SherpaModels") ?? ""
        let phoneFst = Bundle.main.path(forResource: "phone-zh", ofType: "fst", inDirectory: "SherpaModels") ?? ""
        let numberFst = Bundle.main.path(forResource: "number-zh", ofType: "fst", inDirectory: "SherpaModels") ?? ""

        var ruleFsts = ""
        let fsts = [dateFst, phoneFst, numberFst].filter { !$0.isEmpty }
        if !fsts.isEmpty {
            ruleFsts = fsts.joined(separator: ",")
        }

        // Kokoro model config
        let kokoro = sherpaOnnxOfflineTtsKokoroModelConfig(
            model: modelPath,
            voices: voicesPath,
            tokens: tokensPath,
            dataDir: dataDir,
            lengthScale: 1.0,
            dictDir: dictDir,
            lexicon: lexicon
        )

        let modelConfig = sherpaOnnxOfflineTtsModelConfig(
            kokoro: kokoro,
            numThreads: 2,
            debug: 0
        )

        var config = sherpaOnnxOfflineTtsConfig(
            model: modelConfig,
            ruleFsts: ruleFsts
        )

        tts = SherpaOnnxOfflineTtsWrapper(config: &config)

        if tts?.tts != nil {
            isAvailable = true
            print("[SherpaTTS] Kokoro v1.1 model loaded successfully.")
        } else {
            isAvailable = false
            print("[SherpaTTS] Failed to initialize Kokoro TTS engine.")
        }
    }

    // MARK: - Synthesis

    /// Synthesize text to a WAV file on a background thread.
    ///
    /// - Parameters:
    ///   - text: The text to synthesize.
    ///   - speed: Speech speed multiplier (1.0 = normal).
    ///   - speakerId: Speaker ID (0-102 for Kokoro v1.1).
    /// - Returns: URL to the generated WAV file, or nil on failure.
    func synthesize(text: String, speed: Float = 1.0, speakerId: Int = 0) async -> URL? {
        guard isAvailable, let tts else { return nil }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Run generation on a background thread to avoid blocking the main thread.
        return await Task.detached(priority: .userInitiated) {
            let audio = tts.generate(text: trimmed, sid: speakerId, speed: speed)

            guard audio.n > 0 else {
                print("[SherpaTTS] Generation returned empty audio for: \(trimmed.prefix(40))...")
                return nil as URL?
            }

            // Write to temp file
            let tempDir = FileManager.default.temporaryDirectory
            let filename = "sherpa_tts_\(UUID().uuidString).wav"
            let outputURL = tempDir.appendingPathComponent(filename)

            let result = audio.save(filename: outputURL.path)
            if result != 0 {
                return outputURL
            } else {
                print("[SherpaTTS] Failed to save WAV file.")
                return nil as URL?
            }
        }.value
    }

    /// Clean up old generated WAV files from temp directory.
    func cleanupTempFiles() {
        let tempDir = FileManager.default.temporaryDirectory
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil) else { return }

        for file in files where file.lastPathComponent.hasPrefix("sherpa_tts_") && file.pathExtension == "wav" {
            try? fm.removeItem(at: file)
        }
    }
}
