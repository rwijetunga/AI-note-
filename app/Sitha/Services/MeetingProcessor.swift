import Foundation

/// Runs the pipeline: audio -> transcript (ElevenLabs/OpenAI) -> English notes + actions + plan (Claude).
@MainActor
enum MeetingProcessor {
    private static var active: Set<UUID> = []

    static func isActive(_ meeting: Meeting) -> Bool {
        active.contains(meeting.id)
    }

    static func process(_ meeting: Meeting, settings: AppSettings, retranscribe: Bool = true) async {
        guard !active.contains(meeting.id) else { return }
        active.insert(meeting.id)
        defer { active.remove(meeting.id) }

        meeting.errorMessage = nil
        do {
            if retranscribe || meeting.transcript.trimmed.isEmpty {
                meeting.status = .transcribing
                let transcriber = try settings.makeTranscriber()
                let result = try await transcriber.transcribe(fileURL: meeting.audioURL)
                guard !result.text.trimmed.isEmpty else {
                    throw APIError.other("No speech was detected in this recording.")
                }
                meeting.transcript = result.text
                meeting.detectedLanguage = result.language
            }

            meeting.status = .analyzing
            let analyzer = try settings.makeAnalyzer()
            let notes = try await analyzer.analyze(
                transcript: meeting.transcript,
                meetingDate: meeting.createdAt,
                durationSeconds: meeting.durationSeconds,
                glossary: settings.glossary,
                userName: settings.userName
            )
            meeting.notes = notes
            meeting.completedActionIndices = []
            if meeting.titleIsAuto, !notes.title.trimmed.isEmpty {
                meeting.title = notes.title
            }
            meeting.status = .ready
        } catch {
            meeting.status = .failed
            meeting.errorMessage = error.localizedDescription
        }
    }

    /// If the app was closed mid-processing, mark those meetings as failed so the user can retry.
    static func recoverInterrupted(_ meetings: [Meeting]) {
        for m in meetings where m.isProcessing && !active.contains(m.id) {
            m.status = .failed
            m.errorMessage = "Processing was interrupted. Tap Retry."
        }
    }
}
