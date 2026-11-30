import SwiftUI

struct RecorderView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var recorder = AudioRecorder()
    @State private var errorText: String?

    /// Called with (fileName, durationSeconds) when the user stops recording.
    var onFinish: (String, Double) -> Void

    var body: some View {
        VStack(spacing: 28) {
            HStack {
                Button("Cancel") {
                    recorder.cancel()
                    dismiss()
                }
                Spacer()
            }

            Spacer(minLength: 0)

            Text(recorder.isRecording ? "Recording…" : "Ready to record")
                .font(.headline)
                .foregroundStyle(recorder.isRecording ? Color.red : Color.secondary)

            Text(Formatters.duration(recorder.elapsed))
                .font(.system(size: 60, weight: .light, design: .rounded))
                .monospacedDigit()

            LevelMeter(level: recorder.level)
                .frame(height: 10)
                .padding(.horizontal, 40)

            Button(action: toggle) {
                ZStack {
                    Circle()
                        .fill(recorder.isRecording ? Color.red : Color.accentColor)
                        .frame(width: 92, height: 92)
                        .shadow(radius: 6)
                    Image(systemName: recorder.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(recorder.isRecording ? "Stop recording" : "Start recording")

            if let errorText {
                Text(errorText)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 0)

            Text("Place your device near the speakers. Sinhala, English and mixed speech all work. Recording continues if you lock your iPhone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(minWidth: 380, minHeight: 520)
        .interactiveDismissDisabled(recorder.isRecording)
    }

    private func toggle() {
        if recorder.isRecording {
            if let result = recorder.stop() {
                onFinish(result.fileName, result.duration)
            }
            dismiss()
        } else {
            errorText = nil
            Task {
                do {
                    try await recorder.start()
                } catch {
                    errorText = error.localizedDescription
                }
            }
        }
    }
}

struct LevelMeter: View {
    let level: Float

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.2))
                Capsule()
                    .fill(Color.red.opacity(0.8))
                    .frame(width: geo.size.width * CGFloat(level))
                    .animation(.linear(duration: 0.1), value: level)
            }
        }
    }
}
