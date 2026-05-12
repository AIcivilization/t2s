import AVFoundation
import Foundation
import SwiftUI

@MainActor
final class ReaderStore: ObservableObject {
    @Published private(set) var documents: [ReadableDocument] = []
    @Published private(set) var voices: [VoiceProfile] = VoiceProfile.builtInProfiles
    @Published private(set) var systemVoiceOptions: [SystemSpeechVoiceOption] = []
    @Published var session: PlaybackSession = .empty
    @Published var avatarLevel: Double = 0
    @Published var liveCaptionText = ""
    @Published var liveCaptionOffset = 0
    @Published var isBusy = false
    @Published var userMessage: String?

    private let persistence = PersistenceStore()
    private let extractor = DocumentTextExtractor()
    private let playback = SpeechPlaybackController()
    private let previewSynthesizer = AVSpeechSynthesizer()
    private var previewPlayer: AVAudioPlayer?
    private var voiceChangeObserver: NSObjectProtocol?

    init() {
        playback.onStatusChange = { [weak self] status, message in
            guard let self else { return }
            self.session.status = status
            self.session.lastErrorMessage = message
            if status == .failed, let message {
                self.userMessage = message
            }
            Task { try? await self.persistence.saveSession(self.session) }
        }

        playback.onParagraphChange = { [weak self] index in
            guard let self else { return }
            self.session.paragraphIndex = index
            self.updateProgress(forParagraph: index)
            Task {
                try? await self.persistence.saveSession(self.session)
                try? await self.persistence.saveDocuments(self.documents)
            }
        }

        playback.onAudioLevelChange = { [weak self] level in
            self?.avatarLevel = level
        }

        playback.onCaptionChange = { [weak self] text, offset in
            guard let self else { return }
            self.liveCaptionText = text
            self.liveCaptionOffset = offset
        }

        if #available(iOS 17.0, *) {
            voiceChangeObserver = NotificationCenter.default.addObserver(
                forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshSystemVoiceOptions()
                }
            }
        }
    }

    func bootstrap() async {
        do {
            try await persistence.prepare()
            voices = VoiceProfile.builtInProfiles
            refreshSystemVoiceOptions()
            documents = try await persistence.loadDocuments()
            session = try await persistence.loadSession()
            migrateVoiceSelectionIfNeeded()
            try await seedBundledDocumentsIfNeeded()

            if selectedVoiceIDIsMissing {
                session.voiceProfileID = VoiceProfile.systemFemale.id
            }
            if selectedVoice.kokoroSpeakerId != nil {
                session.voiceProfileID = VoiceProfile.systemFemale.id
            }

            if session.currentDocumentID == nil {
                session.currentDocumentID = documents.first?.id
            }

            if session.status == .loading || session.status == .playing {
                session.status = .idle
                session.lastErrorMessage = nil
            }
            if session.status == .paused {
                session.status = .idle
                session.lastErrorMessage = nil
            }
            session.rate = 1.0

            try await persistence.saveSession(session)
            try await persistence.saveVoices([])
        } catch {
            userMessage = error.localizedDescription
        }
    }

    var selectedDocument: ReadableDocument? {
        guard let id = session.currentDocumentID else { return documents.first }
        return documents.first { $0.id == id } ?? documents.first
    }

    var selectedVoice: VoiceProfile {
        voices.first { $0.id == session.voiceProfileID } ?? VoiceProfile.systemFemale
    }

    func importDocument(from url: URL) async {
        await runBusy {
            let document = try await self.extractor.extractDocument(from: url)
            self.documents.insert(document, at: 0)
            self.session.currentDocumentID = document.id
            self.session.paragraphIndex = 0
            try await self.persistence.saveDocuments(self.documents)
            try await self.persistence.saveSession(self.session)
            self.userMessage = "已导入 \(document.title)"
        }
    }

    func selectDocument(_ document: ReadableDocument) {
        session.currentDocumentID = document.id
        session.paragraphIndex = Int(document.readingProgress * Double(max(document.paragraphs.count - 1, 0)))
        Task { try? await persistence.saveSession(session) }
    }

    func selectVoice(_ voice: VoiceProfile) {
        guard voice.isSystemVoice else { return }
        let shouldRestartPlayback = session.status == .playing
        session.voiceProfileID = voice.id

        if shouldRestartPlayback {
            playback.interrupt()
            play()
        }

        Task { try? await persistence.saveSession(session) }
    }

    func setPresenterVoice(isMale: Bool) {
        let targetID = isMale ? VoiceProfile.systemMale.id : VoiceProfile.systemFemale.id
        guard session.voiceProfileID != targetID else { return }

        let shouldRestartPlayback = session.status == .playing
        session.voiceProfileID = targetID

        if shouldRestartPlayback {
            playback.interrupt()
            play()
        }

        Task { try? await persistence.saveSession(session) }
    }

    func setRate(_ rate: Double) {
        let shouldRestartPlayback = session.status == .playing
        let shouldKeepPaused = session.status == .paused
        session.rate = rate
        if shouldRestartPlayback || shouldKeepPaused {
            playback.interrupt()
            if shouldRestartPlayback {
                play()
            } else {
                session.status = .paused
            }
        }
        Task { try? await persistence.saveSession(session) }
    }

    func seek(to progress: Double, resumeIfPlaying: Bool = false) {
        guard let document = selectedDocument,
              let documentIndex = documents.firstIndex(where: { $0.id == document.id }) else {
            return
        }

        let paragraphs = max(document.paragraphs.count - 1, 0)
        let clampedProgress = min(1, max(0, progress))
        let paragraphIndex = paragraphs == 0 ? 0 : Int((clampedProgress * Double(paragraphs)).rounded())
        session.currentDocumentID = document.id
        session.paragraphIndex = min(max(paragraphIndex, 0), paragraphs)
        documents[documentIndex].readingProgress = clampedProgress

        if resumeIfPlaying {
            play()
        }

        Task {
            try? await persistence.saveDocuments(documents)
            try? await persistence.saveSession(session)
        }
    }

    func play() {
        guard let document = selectedDocument else {
            userMessage = "请先导入文档。"
            return
        }

        guard !document.paragraphs.isEmpty else {
            userMessage = "这本文档没有可朗读的文字。"
            session.status = .failed
            return
        }

        session.currentDocumentID = document.id
        if selectedVoiceIDIsMissing {
            session.voiceProfileID = VoiceProfile.systemFemale.id
        }
        if session.rate <= 0 {
            session.rate = 1.0
        }
        session.status = .loading
        session.lastErrorMessage = nil
        liveCaptionText = ""
        liveCaptionOffset = 0
        userMessage = nil

        playback.start(
            paragraphs: document.paragraphs,
            at: session.paragraphIndex,
            rate: session.rate,
            language: inferLanguage(from: document.extractedText),
            speakerId: selectedVoice.kokoroSpeakerId ?? 0,
            systemVoiceIdentifier: selectedSystemVoiceIdentifier ?? selectedVoice.systemVoiceIdentifier,
            forceSystemVoice: selectedVoiceIsSystemProfile
        )
    }

    func previewSystemVoice(_ option: SystemSpeechVoiceOption) {
        playback.interrupt()
        session.status = .idle
        avatarLevel = 0
        stopPreview()
        configurePlaybackSession()

        let utterance = AVSpeechUtterance(string: "你好，我是\(option.name)。现在为你试读一段中文小说。夜色渐深，窗外的风声慢慢安静下来。")
        utterance.voice = AVSpeechSynthesisVoice(identifier: option.id)
        previewSynthesizer.speak(utterance)
    }

    func previewBuiltInVoice(_ profile: VoiceProfile) {
        playback.interrupt()
        session.status = .idle
        avatarLevel = 0
        stopPreview()
        configurePlaybackSession()

        guard let speakerId = profile.kokoroSpeakerId else {
            userMessage = "\(profile.name) 暂无内置试听。"
            return
        }

        let resourceName = "preview_sherpa_kokoro_\(speakerId)"
        guard let url = Bundle.main.url(
            forResource: resourceName,
            withExtension: "wav",
            subdirectory: "VoicePreviews"
        ) else {
            userMessage = "\(profile.name) 的试听音频未内置。"
            return
        }

        do {
            previewPlayer = try AVAudioPlayer(contentsOf: url)
            previewPlayer?.prepareToPlay()
            previewPlayer?.play()
        } catch {
            userMessage = "试听播放失败：\(error.localizedDescription)"
        }
    }

    func stopPreview() {
        previewSynthesizer.stopSpeaking(at: .immediate)
        previewPlayer?.stop()
        previewPlayer = nil
    }

    func rescanSystemVoices() {
        refreshSystemVoiceOptions()
    }

    func requestPersonalVoiceAccess() {
        if #available(iOS 17.0, *) {
            AVSpeechSynthesizer.requestPersonalVoiceAuthorization { [weak self] status in
                Task { @MainActor in
                    self?.refreshSystemVoiceOptions()
                    self?.userMessage = self?.personalVoiceAuthorizationMessage(for: status)
                }
            }
        } else {
            userMessage = "当前系统不支持个人声音授权。"
        }
    }

    func assignSystemVoice(_ option: SystemSpeechVoiceOption, isMale: Bool) {
        let shouldRestartPlayback = session.status == .playing

        if isMale {
            session.systemMaleVoiceIdentifier = option.id
            session.voiceProfileID = VoiceProfile.systemMale.id
        } else {
            session.systemFemaleVoiceIdentifier = option.id
            session.voiceProfileID = VoiceProfile.systemFemale.id
        }

        if shouldRestartPlayback {
            playback.interrupt()
            play()
        }

        userMessage = "已设为\(isMale ? "男声" : "女声")：\(option.name)"
        Task { try? await persistence.saveSession(session) }
    }

    func pause() {
        playback.pause()
    }

    func resume() {
        if playback.canResume {
            playback.resume()
        } else {
            play()
        }
    }

    func stop() {
        playback.interrupt()
        session.status = .idle
        avatarLevel = 0
        liveCaptionText = ""
        liveCaptionOffset = 0
        Task { try? await persistence.saveSession(session) }
    }

    var liveCaptionRows: [String]? {
        let text = liveCaptionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return captionRows(for: text, offset: liveCaptionOffset)
    }

    func previewCaptionRows(for text: String) -> [String] {
        captionRows(for: text, offset: 0)
    }

    func deleteDocument(_ document: ReadableDocument) {
        documents.removeAll { $0.id == document.id }
        if session.currentDocumentID == document.id {
            session.currentDocumentID = documents.first?.id
            session.paragraphIndex = 0
        }
        Task {
            try? await persistence.saveDocuments(documents)
            try? await persistence.saveSession(session)
        }
    }

    func resetProgress(_ document: ReadableDocument) {
        guard let index = documents.firstIndex(where: { $0.id == document.id }) else { return }
        documents[index].readingProgress = 0
        if session.currentDocumentID == document.id {
            session.paragraphIndex = 0
        }
        Task {
            try? await persistence.saveDocuments(documents)
            try? await persistence.saveSession(session)
        }
    }

    private func updateProgress(forParagraph index: Int) {
        guard let documentID = session.currentDocumentID,
              let documentIndex = documents.firstIndex(where: { $0.id == documentID }) else {
            return
        }

        let count = max(documents[documentIndex].paragraphs.count - 1, 1)
        documents[documentIndex].readingProgress = min(1, max(0, Double(index) / Double(count)))
    }

    private func captionRows(for text: String, offset: Int) -> [String] {
        let segments = captionSegments(for: text)
        guard !segments.isEmpty else {
            return ["", text, "", ""]
        }

        let clampedOffset = min(max(offset, 0), text.count)
        let currentIndex = segments.firstIndex { clampedOffset < $0.end }
            ?? max(segments.count - 1, 0)

        return (-1...2).map { relativeIndex in
            let index = currentIndex + relativeIndex
            guard segments.indices.contains(index) else { return "" }
            return segments[index].text
        }
    }

    private func captionSegments(for text: String) -> [(text: String, start: Int, end: Int)] {
        let normalized = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
        let characters = Array(normalized)
        guard !characters.isEmpty else { return [] }

        let minimumCharacters = 9
        let maximumCharacters = 18
        let sentenceEnders = CharacterSet(charactersIn: "。！？!?；;，,、：:")
        var result: [(text: String, start: Int, end: Int)] = []
        var buffer: [Character] = []
        var start = 0

        func flush(endingAt end: Int) {
            let line = String(buffer).trimmingCharacters(in: .whitespacesAndNewlines)
            if !line.isEmpty {
                result.append((line, start, end))
            }
            buffer.removeAll(keepingCapacity: true)
            start = end
        }

        for (index, character) in characters.enumerated() {
            buffer.append(character)
            let scalar = character.unicodeScalars.first
            let isSentenceEnder = scalar.map { sentenceEnders.contains($0) } ?? false
            let shouldBreakAtPunctuation = buffer.count >= minimumCharacters && isSentenceEnder
            let shouldHardBreak = buffer.count >= maximumCharacters

            if shouldBreakAtPunctuation || shouldHardBreak {
                flush(endingAt: index + 1)
            }
        }

        if !buffer.isEmpty {
            flush(endingAt: characters.count)
        }

        return result
    }

    private var selectedVoiceIDIsMissing: Bool {
        guard let voiceProfileID = session.voiceProfileID else { return true }
        return !VoiceProfile.builtInProfiles.contains { $0.id == voiceProfileID }
    }

    private var selectedSystemVoiceIdentifier: String? {
        if selectedVoice.id == VoiceProfile.systemMale.id {
            return session.systemMaleVoiceIdentifier
        }
        if selectedVoice.id == VoiceProfile.systemFemale.id {
            return session.systemFemaleVoiceIdentifier
        }
        return nil
    }

    private var selectedVoiceIsSystemProfile: Bool {
        selectedVoice.id == VoiceProfile.systemMale.id || selectedVoice.id == VoiceProfile.systemFemale.id
    }

    private func migrateVoiceSelectionIfNeeded() {
        guard session.voiceSelectionVersion != 2 else { return }

        if session.voiceProfileID == VoiceProfile.legacySystemFemaleID,
           session.systemFemaleVoiceIdentifier != nil {
            session.voiceProfileID = VoiceProfile.systemFemale.id
        } else if session.voiceProfileID == VoiceProfile.legacySystemMaleID,
                  session.systemMaleVoiceIdentifier != nil {
            session.voiceProfileID = VoiceProfile.systemMale.id
        }

        session.voiceSelectionVersion = 2
    }

    private func refreshSystemVoiceOptions() {
        systemVoiceOptions = AVSpeechSynthesisVoice.speechVoices()
            .map { voice in
                let traits = voiceTraits(for: voice)
                return SystemSpeechVoiceOption(
                    id: voice.identifier,
                    name: voice.name,
                    language: voice.language,
                    genderLabel: genderLabel(for: voice.gender),
                    qualityLabel: qualityLabel(for: voice.quality),
                    isPersonalVoice: traits.isPersonal,
                    isNoveltyVoice: traits.isNovelty
                )
            }
            .sorted { lhs, rhs in
                voiceSortKey(lhs) < voiceSortKey(rhs)
            }
    }

    private func configurePlaybackSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    private func voiceSortKey(_ option: SystemSpeechVoiceOption) -> String {
        let languageRank: String
        if option.isPersonalVoice {
            languageRank = "0"
        } else if option.language == "zh-CN" {
            languageRank = "0"
        } else if option.language == "zh-TW" {
            languageRank = "1"
        } else if option.language == "zh-HK" {
            languageRank = "2"
        } else if option.language.hasPrefix("zh") || option.language.localizedCaseInsensitiveContains("cmn") {
            languageRank = "3"
        } else {
            languageRank = "4"
        }

        let qualityRank: String
        switch option.qualityLabel {
        case "高质量":
            qualityRank = "0"
        case "增强":
            qualityRank = "1"
        default:
            qualityRank = "2"
        }

        let roleRank: String
        switch option.genderLabel {
        case "男声":
            roleRank = "0"
        case "女声":
            roleRank = "1"
        default:
            roleRank = "2"
        }

        return "\(languageRank)-\(qualityRank)-\(roleRank)-\(option.name)"
    }

    private func voiceTraits(for voice: AVSpeechSynthesisVoice) -> (isPersonal: Bool, isNovelty: Bool) {
        if #available(iOS 17.0, *) {
            return (
                voice.voiceTraits.contains(.isPersonalVoice),
                voice.voiceTraits.contains(.isNoveltyVoice)
            )
        }

        return (false, false)
    }

    private func genderLabel(for gender: AVSpeechSynthesisVoiceGender) -> String {
        switch gender {
        case .male:
            "男声"
        case .female:
            "女声"
        default:
            "未标记"
        }
    }

    private func qualityLabel(for quality: AVSpeechSynthesisVoiceQuality) -> String {
        switch quality {
        case .premium:
            "高质量"
        case .enhanced:
            "增强"
        default:
            "默认"
        }
    }

    private func personalVoiceAuthorizationMessage(for status: AVSpeechSynthesizer.PersonalVoiceAuthorizationStatus) -> String {
        switch status {
        case .authorized:
            "已允许使用个人声音，音色列表已重新扫描。"
        case .denied:
            "没有获得个人声音权限。可到系统设置里允许本 App 使用个人声音。"
        case .unsupported:
            "当前设备或系统不支持个人声音。"
        case .notDetermined:
            "个人声音权限尚未确定。"
        @unknown default:
            "个人声音权限状态未知。"
        }
    }

    private func inferLanguage(from text: String) -> String {
        if text.unicodeScalars.contains(where: { scalar in
            (0x4E00...0x9FFF).contains(Int(scalar.value))
        }) {
            return "zh-CN"
        }
        return "en-US"
    }

    private func seedBundledDocumentsIfNeeded() async throws {
        let sampleURLs = (Bundle.main.urls(forResourcesWithExtension: "epub", subdirectory: nil) ?? [])
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        let missingSamples = sampleURLs.filter { url in
            !documents.contains { $0.originalFileName == url.lastPathComponent }
        }

        guard !missingSamples.isEmpty else { return }

        var seeded: [ReadableDocument] = []
        for url in missingSamples {
            seeded.append(try await extractor.extractDocument(from: url))
        }

        documents.append(contentsOf: seeded)
        try await persistence.saveDocuments(documents)
    }

    private func runBusy(_ operation: @escaping () async throws -> Void) async {
        isBusy = true
        userMessage = nil
        defer { isBusy = false }

        do {
            try await operation()
        } catch {
            userMessage = error.localizedDescription
            session.status = .failed
            session.lastErrorMessage = error.localizedDescription
        }
    }
}
