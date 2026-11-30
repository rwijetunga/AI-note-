import Foundation
import AVFoundation

enum RecorderError: LocalizedError {
    case permissionDenied
    case couldNotStart

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Microphone access is off. Turn it on in Settings > Privacy & Security > Microphone."
        case .couldNotStart:
            return "Could not start recording. Close other apps using the microphone and try again."
        }
    }
}

/// Records compact mono AAC (16 kHz), which is plenty for speech and keeps uploads small.
@MainActor
final class AudioRecorder: NSObject, ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var level: Float = 0   // 0...1

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var fileName: String?

    func start() async throws {
        let granted = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            AVAudioApplication.requestRecordPermission { ok in
                cont.resume(returning: ok)
            }
        }
        guard granted else { throw RecorderError.permissionDenied }

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)
        #endif

        let name = AudioStorage.newFileName()
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]
        let rec = try AVAudioRecorder(url: AudioStorage.url(for: name), settings: settings)
        rec.isMeteringEnabled = true
        guard rec.record() else { throw RecorderError.couldNotStart }

        recorder = rec
        fileName = name
        elapsed = 0
        isRecording = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    /// Stops and returns the saved file, or nil if nothing was recorded.
    func stop() -> (fileName: String, duration: TimeInterval)? {
        guard let rec = recorder, let name = fileName else { return nil }
        let duration = rec.currentTime
        rec.stop()
        cleanup()
        return (name, duration)
    }

    func cancel() {
        recorder?.stop()
        if let name = fileName { AudioStorage.delete(name) }
        cleanup()
    }

    private func tick() {
        guard let rec = recorder, rec.isRecording else { return }
        elapsed = rec.currentTime
        rec.updateMeters()
        let db = rec.averagePower(forChannel: 0)          // -160...0 dB
        level = max(0, min(1, (db + 50) / 50))
    }

    private func cleanup() {
        timer?.invalidate()
        timer = nil
        recorder = nil
        fileName = nil
        isRecording = false
        level = 0
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}
