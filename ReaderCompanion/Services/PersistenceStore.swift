import Foundation

actor PersistenceStore {
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let baseURL: URL

    init() {
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        baseURL = support.appendingPathComponent("ReaderCompanion", isDirectory: true)
    }

    func prepare() throws {
        try FileManager.default.createDirectory(at: baseURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: voiceReferencesURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: importedFilesURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: generatedAudioURL, withIntermediateDirectories: true)
    }

    func loadVoices() throws -> [VoiceProfile] {
        try load([VoiceProfile].self, from: voicesURL, defaultValue: [])
    }

    func saveVoices(_ voices: [VoiceProfile]) throws {
        try save(voices, to: voicesURL)
    }

    func loadDocuments() throws -> [ReadableDocument] {
        try load([ReadableDocument].self, from: documentsURL, defaultValue: [])
    }

    func saveDocuments(_ documents: [ReadableDocument]) throws {
        try save(documents, to: documentsURL)
    }

    func loadSession() throws -> PlaybackSession {
        try load(PlaybackSession.self, from: sessionURL, defaultValue: .empty)
    }

    func saveSession(_ session: PlaybackSession) throws {
        try save(session, to: sessionURL)
    }

    func copyIntoVoiceReferences(_ source: URL, preferredExtension: String) throws -> String {
        try prepare()
        let name = "\(UUID().uuidString).\(preferredExtension)"
        let target = voiceReferencesURL.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.removeItem(at: target)
        }
        try FileManager.default.copyItem(at: source, to: target)
        return name
    }

    func copyIntoImportedFiles(_ source: URL) throws -> String {
        try prepare()
        let name = "\(UUID().uuidString)-\(source.lastPathComponent)"
        let target = importedFilesURL.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.removeItem(at: target)
        }
        try FileManager.default.copyItem(at: source, to: target)
        return name
    }

    func voiceReferenceURL(fileName: String) -> URL {
        voiceReferencesURL.appendingPathComponent(fileName)
    }

    func generatedAudioFileURL(extension preferredExtension: String) throws -> URL {
        try prepare()
        return generatedAudioURL.appendingPathComponent("\(UUID().uuidString).\(preferredExtension)")
    }

    private var voicesURL: URL { baseURL.appendingPathComponent("voices.json") }
    private var documentsURL: URL { baseURL.appendingPathComponent("documents.json") }
    private var sessionURL: URL { baseURL.appendingPathComponent("session.json") }
    private var voiceReferencesURL: URL { baseURL.appendingPathComponent("VoiceReferences", isDirectory: true) }
    private var importedFilesURL: URL { baseURL.appendingPathComponent("ImportedFiles", isDirectory: true) }
    private var generatedAudioURL: URL { baseURL.appendingPathComponent("GeneratedAudio", isDirectory: true) }

    private func load<T: Decodable>(_ type: T.Type, from url: URL, defaultValue: T) throws -> T {
        guard FileManager.default.fileExists(atPath: url.path) else { return defaultValue }
        let data = try Data(contentsOf: url)
        return try decoder.decode(type, from: data)
    }

    private func save<T: Encodable>(_ value: T, to url: URL) throws {
        try prepare()
        let data = try encoder.encode(value)
        try data.write(to: url, options: [.atomic])
    }
}
