import Foundation

/// Turns a (Sinhala / English / mixed) transcript into English notes, action items and an execution plan.
/// Calls the Claude Messages API over HTTPS (there is no official Swift SDK).
struct ClaudeAnalyzer {
    let apiKey: String
    let model: String

    static let systemPrompt = """
    You are a meeting analyst for teams in Sri Lanka. You receive a speech-recognition transcript of a conversation. \
    Speakers may use Sinhala (in Sinhala script or romanised "Singlish"), English, or both in the same sentence, and the \
    transcript will contain recognition errors. Read for meaning across both languages and use context to repair obvious mistakes.

    Write every field in clear, concise business English, except `source_quote`, which must be copied from the transcript \
    in its original language so the user can verify it.

    Field guidance:
    - title: a short, specific meeting title.
    - summary: bottom line up front, 2-4 sentences: what was decided and what happens next.
    - key_points: the important points discussed, one line each.
    - decisions: only things that were actually agreed. made_by is the person or speaker label, or "" if unclear.
    - action_items: concrete commitments. owner is the person who committed or was assigned; use "" if nobody clearly took it, \
    never guess. due_date is YYYY-MM-DD when a date or relative date was said (for example "හෙට" / tomorrow, "ලබන සතියේ" / \
    next week, "Friday"), resolved against the meeting date; otherwise "". timestamp is the [mm:ss] of the source line if present, else "".
    - execution_plan: turn the action items into a realistic plan. Give the objective; phases in dependency order with a timeframe \
    (for example "This week", "Next 2 weeks", "This month"), concrete steps and owners; risks with mitigations (call out unowned \
    tasks, overloaded people and conflicting deadlines); measurable success_metrics; and a suggested next_check_in date or cadence.
    - open_questions: unresolved issues that need follow-up.
    - languages_detected: languages spoken, e.g. ["Sinhala", "English"].

    If the transcript is very short or is not a meeting, still fill the schema with what you can and say so in the summary.
    """

    func analyze(
        transcript: String,
        meetingDate: Date,
        durationSeconds: Double,
        glossary: String,
        userName: String
    ) async throws -> MeetingNotes {
        var context = """
        Meeting date: \(Formatters.isoDay.string(from: meetingDate)) (\(Formatters.weekday.string(from: meetingDate)))
        Duration: \(Formatters.duration(durationSeconds))
        """
        if !userName.trimmed.isEmpty {
            context += "\nThe person who recorded this meeting is \(userName.trimmed) (they may appear as \"I\" or \"me\")."
        }
        if !glossary.trimmed.isEmpty {
            context += "\nCorrect spellings of names and terms used by this team: \(glossary.trimmed)"
        }
        let userMessage = """
        \(context)

        <transcript>
        \(transcript)
        </transcript>
        """

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "system": Self.systemPrompt,
            "thinking": ["type": "adaptive"],
            "output_config": [
                "effort": "medium",
                "format": ["type": "json_schema", "schema": NotesSchema.schema] as [String: Any],
            ] as [String: Any],
            // If a safety classifier declines, the API retries on Anthropic's recommended fallback model.
            "fallbacks": "default",
            "messages": [
                ["role": "user", "content": userMessage],
            ],
        ]

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await HTTP.send(request)
        let response: MessagesResponse
        do {
            response = try JSONDecoder().decode(MessagesResponse.self, from: data)
        } catch {
            throw APIError.invalidResponse("Unexpected response from Claude.")
        }

        switch response.stop_reason {
        case "refusal":
            throw APIError.refusal("Claude declined to analyse this transcript.")
        case "max_tokens":
            throw APIError.other("The notes were cut off because the meeting is very long. Try Claude Opus, or split the recording.")
        default:
            break
        }

        let json = response.content
            .filter { $0.type == "text" }
            .compactMap(\.text)
            .joined()
        guard let jsonData = json.data(using: .utf8),
              let notes = try? MeetingNotes.decoder.decode(MeetingNotes.self, from: jsonData) else {
            throw APIError.invalidResponse("Claude's notes could not be read. Tap Retry.")
        }
        return notes
    }
}

private struct MessagesResponse: Decodable {
    struct Block: Decodable {
        let type: String
        let text: String?
    }
    let content: [Block]
    let stop_reason: String?
}
