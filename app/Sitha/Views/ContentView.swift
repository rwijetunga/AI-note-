import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var settings: AppSettings
    @Query(sort: \Meeting.createdAt, order: .reverse) private var meetings: [Meeting]

    @State private var selection: Meeting?
    @State private var showRecorder = false
    @State private var showImporter = false
    @State private var showSettings = false
    @State private var importError: String?

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                if !settings.isConfigured {
                    setupBanner
                }
                ForEach(meetings) { meeting in
                    NavigationLink(value: meeting) {
                        MeetingRow(meeting: meeting)
                    }
                    .contextMenu {
                        Button("Delete", role: .destructive) { deleteMeeting(meeting) }
                    }
                }
                .onDelete(perform: delete)
            }
            .overlay {
                if meetings.isEmpty {
                    ContentUnavailableView(
                        "No meetings yet",
                        systemImage: "waveform",
                        description: Text("Record a conversation in Sinhala, English or both, and get English notes, action items and a plan.")
                    )
                }
            }
            .navigationTitle("Sitha")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 240, ideal: 280)
            #endif
            .toolbar { toolbarContent }
        } detail: {
            if let selection {
                MeetingDetailView(meeting: selection)
            } else {
                ContentUnavailableView("Select a meeting", systemImage: "doc.text.magnifyingglass")
            }
        }
        .sheet(isPresented: $showRecorder) {
            RecorderView { fileName, duration in
                addMeeting(fileName: fileName, duration: duration)
            }
        }
        #if os(iOS)
        .sheet(isPresented: $showSettings) {
            NavigationStack { SettingsView() }
        }
        #endif
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.audio, .mpeg4Audio, .mp3, .wav],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .alert("Couldn't import audio", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
        .task {
            await MeetingProcessor.recoverInterrupted(meetings)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                showRecorder = true
            } label: {
                Label("Record", systemImage: "record.circle")
            }
            .keyboardShortcut("r", modifiers: .command)
        }
        ToolbarItem {
            Button {
                showImporter = true
            } label: {
                Label("Import Audio", systemImage: "square.and.arrow.down")
            }
        }
        #if os(iOS)
        ToolbarItem(placement: .topBarLeading) {
            Button {
                showSettings = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
        }
        #endif
    }

    private var setupBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Finish setup", systemImage: "key.fill")
                .font(.headline)
            Text("Add your Claude and transcription API keys to start.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            #if os(macOS)
            SettingsLink { Text("Open Settings") }
            #else
            Button("Open Settings") { showSettings = true }
            #endif
        }
        .padding(.vertical, 6)
    }

    private func addMeeting(fileName: String, duration: Double) {
        let title = "Meeting · " + Date.now.formatted(date: .abbreviated, time: .shortened)
        let meeting = Meeting(title: title, audioFileName: fileName, durationSeconds: duration)
        context.insert(meeting)
        selection = meeting
        Task { await MeetingProcessor.process(meeting, settings: settings) }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            importError = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let name = try AudioStorage.importFile(from: url)
                Task {
                    let duration = await AudioStorage.duration(of: AudioStorage.url(for: name))
                    addMeeting(fileName: name, duration: duration)
                }
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        let doomed = offsets.map { meetings[$0] }
        doomed.forEach(deleteMeeting)
    }

    private func deleteMeeting(_ meeting: Meeting) {
        if selection == meeting { selection = nil }
        AudioStorage.delete(meeting.audioFileName)
        context.delete(meeting)
    }
}

struct MeetingRow: View {
    let meeting: Meeting

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(meeting.title)
                .font(.headline)
                .lineLimit(2)
            HStack(spacing: 6) {
                Text(meeting.createdAt, format: .dateTime.day().month().hour().minute())
                Text("·")
                Text(meeting.durationText)
                Spacer()
                statusBadge
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch meeting.status {
        case .transcribing, .analyzing:
            ProgressView().controlSize(.small)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .ready:
            if let count = meeting.notes?.actionItems.count, count > 0 {
                Label("\(count)", systemImage: "checklist")
            }
        case .recorded:
            EmptyView()
        }
    }
}
