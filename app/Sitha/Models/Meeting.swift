import Foundation
import SwiftData

enum MeetingStatus: String, Codable {
    case recorded
    case transcribing
    case analyzing
    case ready
    case failed
}

@Model
final class Meeting {
    var id: UUID
    var title: String
    var titleIsAuto: Bool
    var createdAt: Date
    var durationSeconds: Double
    var audioFileName: String
    var statusRaw: String
    var transcript: String
    var detectedLanguage: String
    var notesData: Data?
    var errorMessage: String?
    var completedActionIndices: [Int]

    init(title: String, audioFileName: String, durationSeconds: Double, createdAt: Date = .now) {
        self.id = UUID()
        self.title = title
        self.titleIsAuto = true
        self.createdAt = createdAt
        self.durationSeconds = durationSeconds
        self.audioFileName = audioFileName
        self.statusRaw = MeetingStatus.recorded.rawValue
        self.transcript = ""
        self.detectedLanguage = ""
        self.notesData = nil
        self.errorMessage = nil
        self.completedActionIndices = []
    }

    var status: MeetingStatus {
        get { MeetingStatus(rawValue: statusRaw) ?? .failed }
        set { statusRaw = newValue.rawValue }
    }

    var isProcessing: Bool {
        status == .transcribing || status == .analyzing
    }

    var notes: MeetingNotes? {
        get {
            guard let notesData else { return nil }
            return try? MeetingNotes.decoder.decode(MeetingNotes.self, from: notesData)
        }
        set {
            notesData = newValue.flatMap { try? MeetingNotes.encoder.encode($0) }
        }
    }

    var audioURL: URL {
        AudioStorage.url(for: audioFileName)
    }

    var durationText: String {
        Formatters.duration(durationSeconds)
    }
}
