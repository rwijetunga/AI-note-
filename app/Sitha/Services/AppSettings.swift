import Foundation

enum TranscriptionProvider: String, CaseIterable, Identifiable {
    case elevenLabs
    case openAI

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .elevenLabs: return "ElevenLabs Scribe (speaker labels)"
        case .openAI: return "OpenAI (no speaker labels)"
        }
    }

    var defaultModel: String {
        switch self {
        case .elevenLabs: return "scribe_v2"
        case .openAI: return "gpt-4o-transcribe"
        }
    }

    var keyURL: URL {
        switch self {
        case .elevenLabs: return URL(string: "https://elevenlabs.io/app/settings/api-keys")!
        case .openAI: return URL(string: "https://platform.openai.com/api-keys")!
        }
    }
}

enum LanguageHint: String, CaseIterable, Identifiable {
    case auto
    case sinhala
    case english

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "Auto-detect (best for mixed Sinhala + English)"
        case .sinhala: return "Mostly Sinhala"
        case .english: return "Mostly English"
        }
    }

    /// ISO-639-1 code, or nil to let the provider detect the language.
    var isoCode: String? {
        switch self {
        case .auto: return nil
        case .sinhala: return "si"
        case .english: return "en"
        }
    }
}

struct ClaudeModelOption: Identifiable, Hashable {
    let id: String
    let label: String

    static let all: [ClaudeModelOption] = [
        ClaudeModelOption(id: "claude-opus-5-5", label: "Claude Opus 5.5 (best quality)"),
        ClaudeModelOption(id: "claude-sonnet-5-5", label: "Claude Sonnet 5.5 (faster, cheaper)"),
    ]
}

/// User preferences. Non-secret values live in UserDefaults; API keys live in the Keychain.
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var provider: TranscriptionProvider {
        didSet { defaults.set(provider.rawValue, forKey: Keys.provider) }
    }
    @Published var languageHint: LanguageHint {
        didSet { defaults.set(languageHint.rawValue, forKey: Keys.languageHint) }
    }
    @Published var claudeModel: String {
        didSet { defaults.set(claudeModel, forKey: Keys.claudeModel) }
    }
    @Published var elevenLabsModel: String {
        didSet { defaults.set(elevenLabsModel, forKey: Keys.elevenLabsModel) }
    }
    @Published var openAIModel: String {
        didSet { defaults.set(openAIModel, forKey: Keys.openAIModel) }
    }
    @Published var userName: String {
        didSet { defaults.set(userName, forKey: Keys.userName) }
    }
    @Published var glossary: String {
        didSet { defaults.set(glossary, forKey: Keys.glossary) }
    }

    @Published var anthropicKey: String {
        didSet { Keychain.set(anthropicKey, for: Keys.anthropicKey) }
    }
    @Published var elevenLabsKey: String {
        didSet { Keychain.set(elevenLabsKey, for: Keys.elevenLabsKey) }
    }
    @Published var openAIKey: String {
        didSet { Keychain.set(openAIKey, for: Keys.openAIKey) }
    }

    init() {
        let defaults = UserDefaults.standard
        provider = TranscriptionProvider(rawValue: defaults.string(forKey: Keys.provider) ?? "") ?? .elevenLabs
        languageHint = LanguageHint(rawValue: defaults.string(forKey: Keys.languageHint) ?? "") ?? .auto
        claudeModel = defaults.string(forKey: Keys.claudeModel) ?? ClaudeModelOption.all[0].id
        elevenLabsModel = defaults.string(forKey: Keys.elevenLabsModel) ?? TranscriptionProvider.elevenLabs.defaultModel
        openAIModel = defaults.string(forKey: Keys.openAIModel) ?? TranscriptionProvider.openAI.defaultModel
        userName = defaults.string(forKey: Keys.userName) ?? ""
        glossary = defaults.string(forKey: Keys.glossary) ?? ""
        anthropicKey = Keychain.get(Keys.anthropicKey) ?? ""
        elevenLabsKey = Keychain.get(Keys.elevenLabsKey) ?? ""
        openAIKey = Keychain.get(Keys.openAIKey) ?? ""
    }

    var transcriptionKey: String {
        provider == .elevenLabs ? elevenLabsKey : openAIKey
    }

    var isConfigured: Bool {
        !anthropicKey.trimmed.isEmpty && !transcriptionKey.trimmed.isEmpty
    }

    func makeTranscriber() throws -> TranscriptionService {
        switch provider {
        case .elevenLabs:
            let key = elevenLabsKey.trimmed
            guard !key.isEmpty else { throw APIError.missingKey("ElevenLabs") }
            return ElevenLabsTranscriber(
                apiKey: key,
                model: elevenLabsModel.trimmed.isEmpty ? provider.defaultModel : elevenLabsModel.trimmed,
                languageCode: languageHint.isoCode
            )
        case .openAI:
            let key = openAIKey.trimmed
            guard !key.isEmpty else { throw APIError.missingKey("OpenAI") }
            return OpenAITranscriber(
                apiKey: key,
                model: openAIModel.trimmed.isEmpty ? provider.defaultModel : openAIModel.trimmed,
                languageCode: languageHint.isoCode,
                glossary: glossary
            )
        }
    }

    func makeAnalyzer() throws -> ClaudeAnalyzer {
        let key = anthropicKey.trimmed
        guard !key.isEmpty else { throw APIError.missingKey("Anthropic (Claude)") }
        return ClaudeAnalyzer(apiKey: key, model: claudeModel)
    }

    private enum Keys {
        static let provider = "provider"
        static let languageHint = "languageHint"
        static let claudeModel = "claudeModel"
        static let elevenLabsModel = "elevenLabsModel"
        static let openAIModel = "openAIModel"
        static let userName = "userName"
        static let glossary = "glossary"
        static let anthropicKey = "anthropic-api-key"
        static let elevenLabsKey = "elevenlabs-api-key"
        static let openAIKey = "openai-api-key"
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
