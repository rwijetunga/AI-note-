import Foundation

struct TranscriptResult {
    var text: String
    var language: String
}

protocol TranscriptionService {
    func transcribe(fileURL: URL) async throws -> TranscriptResult
}

enum AudioMime {
    static func type(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "m4a", "mp4", "aac": return "audio/mp4"
        case "mp3": return "audio/mpeg"
        case "wav": return "audio/wav"
        case "ogg", "opus": return "audio/ogg"
        case "flac": return "audio/flac"
        case "webm": return "audio/webm"
        default: return "application/octet-stream"
        }
    }

    static func loadData(_ url: URL) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try Data(contentsOf: url)
        }.value
    }
}

// MARK: - ElevenLabs Scribe
// Docs: https://elevenlabs.io/docs/api-reference/speech-to-text/convert

struct ElevenLabsTranscriber: TranscriptionService {
    let apiKey: String
    let model: String
    let languageCode: String?

    func transcribe(fileURL: URL) async throws -> TranscriptResult {
        let audio = try await AudioMime.loadData(fileURL)

        var form = MultipartForm()
        form.addField("model_id", model)
        form.addField("diarize", "true")
        if let languageCode {
            form.addField("language_code", languageCode)
        }
        form.addFile("file", fileName: fileURL.lastPathComponent, mimeType: AudioMime.type(for: fileURL), data: audio)

        var request = URLRequest(url: URL(string: "https://api.elevenlabs.io/v1/speech-to-text")!)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        request.setValue(form.contentType, forHTTPHeaderField: "Content-Type")

        let data = try await HTTP.upload(request, body: form.finalized())
        let decoded: Response
        do {
            decoded = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw APIError.invalidResponse("Unexpected transcription response from ElevenLabs.")
        }
        let text = Self.speakerTranscript(words: decoded.words ?? [], fallback: decoded.text)
        return TranscriptResult(text: text, language: decoded.language_code ?? "")
    }

    struct Response: Decodable {
        let text: String
        let language_code: String?
        let words: [Word]?
    }

    struct Word: Decodable {
        let text: String
        let start: Double?
        let type: String?
        let speaker_id: String?
    }

    /// Groups word-level output into "[mm:ss] Speaker N: ..." lines.
    static func speakerTranscript(words: [Word], fallback: String) -> String {
        guard !words.isEmpty else { return fallback }
        var lines: [String] = []
        var currentSpeaker: String?
        var currentText = ""
        var currentStart: Double = 0

        func flush() {
            let t = currentText.trimmed
            guard !t.isEmpty else { return }
            let label = speakerLabel(currentSpeaker)
            lines.append("[\(Formatters.duration(currentStart).paddedTimestamp)] \(label): \(t)")
        }

        for word in words {
            if word.type == "audio_event" { continue }
            let speaker = word.speaker_id ?? currentSpeaker
            if speaker != currentSpeaker, word.type != "spacing" {
                flush()
                currentSpeaker = speaker
                currentText = ""
                currentStart = word.start ?? currentStart
            }
            currentText += word.text
        }
        flush()
        return lines.isEmpty ? fallback : lines.joined(separator: "\n")
    }

    private static func speakerLabel(_ id: String?) -> String {
        guard let id else { return "Speaker" }
        // "speaker_0" -> "Speaker 1"
        if let n = Int(id.split(separator: "_").last ?? "") {
            return "Speaker \(n + 1)"
        }
        return id
    }
}

// MARK: - OpenAI
// Docs: https://platform.openai.com/docs/api-reference/audio/createTranscription

struct OpenAITranscriber: TranscriptionService {
    let apiKey: String
    let model: String
    let languageCode: String?
    let glossary: String

    private static let maxBytes = 25 * 1024 * 1024

    func transcribe(fileURL: URL) async throws -> TranscriptResult {
        let audio = try await AudioMime.loadData(fileURL)
        guard audio.count <= Self.maxBytes else {
            throw APIError.fileTooLarge("OpenAI accepts files up to 25 MB (about 90 minutes of Sitha audio). Switch to ElevenLabs in Settings for longer meetings.")
        }

        var prompt = "A business meeting in Sri Lanka. Speakers mix Sinhala and English, often in the same sentence. Write Sinhala in Sinhala script and English in English."
        if !glossary.trimmed.isEmpty {
            prompt += " Names and terms: \(glossary.trimmed)"
        }

        var form = MultipartForm()
        form.addField("model", model)
        form.addField("response_format", "json")
        form.addField("prompt", prompt)
        if let languageCode {
            form.addField("language", languageCode)
        }
        form.addFile("file", fileName: fileURL.lastPathComponent, mimeType: AudioMime.type(for: fileURL), data: audio)

        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/audio/transcriptions")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue(form.contentType, forHTTPHeaderField: "Content-Type")

        let data = try await HTTP.upload(request, body: form.finalized())
        struct Response: Decodable { let text: String; let language: String? }
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else {
            throw APIError.invalidResponse("Unexpected transcription response from OpenAI.")
        }
        return TranscriptResult(text: decoded.text, language: decoded.language ?? languageCode ?? "")
    }
}

private extension String {
    /// "3:07" -> "03:07" so timestamps line up.
    var paddedTimestamp: String {
        let parts = split(separator: ":")
        if parts.count == 2, parts[0].count == 1 { return "0" + self }
        return self
    }
}
