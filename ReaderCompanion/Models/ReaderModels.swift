import Foundation

struct SystemSpeechVoiceOption: Identifiable, Hashable {
    var id: String
    var name: String
    var language: String
    var genderLabel: String
    var qualityLabel: String
    var isPersonalVoice: Bool = false
    var isNoveltyVoice: Bool = false

    var displayName: String {
        "\(name) · \(language)"
    }

    var detail: String {
        let traits = [
            isPersonalVoice ? "个人声音" : nil,
            isNoveltyVoice ? "趣味声音" : nil
        ].compactMap { $0 }

        if traits.isEmpty {
            return "\(genderLabel) · \(qualityLabel)"
        }

        return "\(genderLabel) · \(qualityLabel) · \(traits.joined(separator: " · "))"
    }
}

enum VoiceSourceType: String, Codable, CaseIterable, Identifiable {
    case recording
    case audioFile
    case videoFile

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recording: "录音"
        case .audioFile: "音频文件"
        case .videoFile: "视频文件"
        }
    }
}

enum VoiceModelState: String, Codable {
    case ready
    case fallbackSystemVoice
    case needsLocalModel
    case failed
}

struct VoiceProfile: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var sourceType: VoiceSourceType
    var referenceFileName: String
    var referenceFingerprint: String
    var referenceText: String?
    var modelVersion: String
    var createdAt: Date
    var hasConsent: Bool
    var modelState: VoiceModelState

    static let systemFemale = VoiceProfile(
        id: UUID(uuidString: "00000000-0000-0000-0000-00000000F001")!,
        name: "系统女声",
        sourceType: .recording,
        referenceFileName: "",
        referenceFingerprint: "system-female",
        referenceText: nil,
        modelVersion: "ios-system-female",
        createdAt: Date(timeIntervalSince1970: 0),
        hasConsent: true,
        modelState: .ready
    )

    static let systemMale = VoiceProfile(
        id: UUID(uuidString: "00000000-0000-0000-0000-00000000F002")!,
        name: "系统男声",
        sourceType: .recording,
        referenceFileName: "",
        referenceFingerprint: "system-male",
        referenceText: nil,
        modelVersion: "ios-system-male",
        createdAt: Date(timeIntervalSince1970: 0),
        hasConsent: true,
        modelState: .ready
    )

    static let systemNarrator = systemFemale

    // MARK: - Kokoro v1.1 Speaker Catalog

    /// All Kokoro v1.1 Chinese speakers (zf_ = female, zm_ = male)
    static let kokoroChineseSpeakers: [(id: Int, code: String, name: String, gender: String)] = [
        (45, "zf_xiaobei",  "小贝",  "女"),
        (46, "zf_xiaoni",   "小妮",  "女"),
        (47, "zf_xiaoxiao", "小晓",  "女"),
        (48, "zf_xiaoyi",   "小伊",  "女"),
        (49, "zm_yunjian",  "云剑",  "男"),
        (50, "zm_yunxi",    "云希",  "男"),
        (51, "zm_yunxia",   "云夏",  "男"),
        (52, "zm_yunyang",  "云阳",  "男"),
    ]

    /// Popular English speakers for users who want English narration
    static let kokoroEnglishSpeakers: [(id: Int, code: String, name: String, gender: String)] = [
        (0,  "af_alloy",   "Alloy",   "F"),
        (2,  "af_bella",   "Bella",   "F"),
        (4,  "af_jessica", "Jessica", "F"),
        (7,  "af_nova",    "Nova",    "F"),
        (9,  "af_sarah",   "Sarah",   "F"),
        (11, "am_adam",    "Adam",    "M"),
        (13, "am_eric",    "Eric",    "M"),
        (16, "am_michael", "Michael", "M"),
    ]

    /// Generate a stable UUID from a speaker ID
    private static func uuidForSpeaker(_ sid: Int) -> UUID {
        let hex = String(format: "%032x", sid + 0xA000)
        let padded = String(repeating: "0", count: max(0, 32 - hex.count)) + hex
        let s = padded
        let uuid = "\(s.prefix(8))-\(s.dropFirst(8).prefix(4))-\(s.dropFirst(12).prefix(4))-\(s.dropFirst(16).prefix(4))-\(s.dropFirst(20))"
        return UUID(uuidString: uuid)!
    }

    static let legacySystemFemaleID = uuidForSpeaker(45)
    static let legacySystemMaleID = uuidForSpeaker(49)

    static func makeKokoroProfile(sid: Int, code: String, name: String, gender: String) -> VoiceProfile {
        VoiceProfile(
            id: uuidForSpeaker(sid),
            name: name,
            sourceType: .recording,
            referenceFileName: "",
            referenceFingerprint: "sherpa-kokoro-\(sid)",
            referenceText: nil,
            modelVersion: "kokoro-v1.1-\(code)",
            createdAt: Date(timeIntervalSince1970: 0),
            hasConsent: true,
            modelState: .ready
        )
    }

    static let builtInProfiles: [VoiceProfile] = {
        var profiles: [VoiceProfile] = [systemFemale, systemMale]
        for s in kokoroChineseSpeakers {
            profiles.append(makeKokoroProfile(sid: s.id, code: s.code, name: s.name, gender: s.gender))
        }
        for s in kokoroEnglishSpeakers {
            profiles.append(makeKokoroProfile(sid: s.id, code: s.code, name: s.name, gender: s.gender))
        }
        return profiles
    }()

    /// Extract the Kokoro speaker ID (0-102) from the fingerprint.
    var kokoroSpeakerId: Int? {
        guard referenceFingerprint.hasPrefix("sherpa-kokoro-") else { return nil }
        return Int(referenceFingerprint.replacingOccurrences(of: "sherpa-kokoro-", with: ""))
    }

    var systemVoiceIdentifier: String? {
        // Built-in sherpa profiles don't have a system voice identifier;
        // the playback controller will use sherpa-onnx directly.
        if referenceFingerprint.hasPrefix("sherpa-") || referenceFingerprint.hasPrefix("system-") {
            return nil
        }
        return referenceFingerprint
    }

    var isSystemVoice: Bool {
        referenceFingerprint.hasPrefix("sherpa-")
            || referenceFingerprint.hasPrefix("system")
    }

    var isBuiltInVoice: Bool {
        isSystemVoice
    }

    static func systemVoiceProfiles() -> [VoiceProfile] {
        builtInProfiles
    }
}

enum ReadableDocumentFormat: String, Codable, CaseIterable, Identifiable {
    case pdf
    case text
    case markdown
    case rtf
    case html
    case epub
    case image
    case unknown

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pdf: "PDF"
        case .text: "TXT"
        case .markdown: "Markdown"
        case .rtf: "RTF"
        case .html: "HTML"
        case .epub: "EPUB"
        case .image: "Image OCR"
        case .unknown: "Unknown"
        }
    }

    var iconName: String {
        switch self {
        case .pdf: "doc.richtext"
        case .text: "doc.text"
        case .markdown: "doc.text"
        case .rtf: "doc.richtext"
        case .html: "safari"
        case .epub: "book"
        case .image: "photo"
        case .unknown: "doc"
        }
    }
}

enum OCRStatus: String, Codable {
    case notNeeded
    case pending
    case processing
    case completed
    case failed
}

struct ReadableDocument: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var format: ReadableDocumentFormat
    var originalFileName: String
    var extractedText: String
    var ocrStatus: OCRStatus
    var readingProgress: Double
    var importedAt: Date

    var paragraphs: [String] {
        extractedText
            .components(separatedBy: CharacterSet.newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var wordCountEstimate: Int {
        extractedText.split { $0.isWhitespace || $0.isNewline }.count
    }
}

enum PlaybackStatus: String, Codable {
    case idle
    case loading
    case playing
    case paused
    case failed
}

struct PlaybackSession: Codable, Equatable {
    var currentDocumentID: UUID?
    var voiceProfileID: UUID?
    var systemFemaleVoiceIdentifier: String?
    var systemMaleVoiceIdentifier: String?
    var voiceSelectionVersion: Int?
    var paragraphIndex: Int
    var rate: Double
    var status: PlaybackStatus
    var generatedCacheFileNames: [String]
    var lastErrorMessage: String?

    static let empty = PlaybackSession(
        currentDocumentID: nil,
        voiceProfileID: VoiceProfile.systemNarrator.id,
        systemFemaleVoiceIdentifier: nil,
        systemMaleVoiceIdentifier: nil,
        voiceSelectionVersion: 2,
        paragraphIndex: 0,
        rate: 1.0,
        status: .idle,
        generatedCacheFileNames: [],
        lastErrorMessage: nil
    )
}

enum ImportPipelineError: LocalizedError {
    case unsupportedFormat(String)
    case emptyText
    case missingConsent
    case recordingUnavailable
    case extractionFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let extensionName):
            "This file type is not supported yet: \(extensionName)"
        case .emptyText:
            "No readable text was found."
        case .missingConsent:
            "Voice creation needs explicit confirmation that you own or may use this voice."
        case .recordingUnavailable:
            "The recording is not available."
        case .extractionFailed(let reason):
            reason
        }
    }
}
