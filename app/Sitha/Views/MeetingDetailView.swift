import SwiftUI
import SwiftData

struct MeetingDetailView: View {
    @Bindable var meeting: Meeting
    @EnvironmentObject private var settings: AppSettings
    @State private var showTranscript = false
    @State private var toast: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                statusSection
                if let notes = meeting.notes {
                    NotesView(meeting: meeting, notes: notes, toast: $toast)
                }
                if !meeting.transcript.isEmpty {
                    transcriptSection
                }
            }
            .padding()
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(meeting.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let notes = meeting.notes {
                ToolbarItem {
                    ShareLink(
                        item: notes.markdown(date: meeting.createdAt, duration: meeting.durationText),
                        subject: Text(notes.title)
                    ) {
                        Label("Share Notes", systemImage: "square.and.arrow.up")
                    }
                }
            }
            ToolbarItem {
                Menu {
                    Button {
                        run(retranscribe: false)
                    } label: {
                        Label("Re-run summary & plan", systemImage: "sparkles")
                    }
                    .disabled(meeting.transcript.isEmpty || meeting.isProcessing)

                    Button {
                        run(retranscribe: true)
                    } label: {
                        Label("Re-transcribe audio", systemImage: "waveform")
                    }
                    .disabled(meeting.isProcessing)
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.callout)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.thinMaterial, in: Capsule())
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task {
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        withAnimation { self.toast = nil }
                    }
            }
        }
        .animation(.default, value: toast)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Title", text: $meeting.title)
                .font(.title2.bold())
                .textFieldStyle(.plain)
                .onChange(of: meeting.title) { _, _ in
                    // Edits made by the user (not by the pipeline) stop auto-titling.
                    if !meeting.isProcessing { meeting.titleIsAuto = false }
                }
            HStack(spacing: 6) {
                Text(meeting.createdAt.formatted(date: .complete, time: .shortened))
                Text("·")
                Text(meeting.durationText)
                if let langs = meeting.notes?.languagesDetected, !langs.isEmpty {
                    Text("·")
                    Text(langs.joined(separator: " + "))
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        switch meeting.status {
        case .transcribing:
            progress("Transcribing audio… long meetings can take a few minutes.")
        case .analyzing:
            progress("Writing English summary, action items and plan…")
        case .failed:
            Card(title: "Something went wrong", systemImage: "exclamationmark.triangle.fill", tint: .orange) {
                Text(meeting.errorMessage ?? "Unknown error")
                    .font(.callout)
                    .textSelection(.enabled)
                Button("Retry") {
                    run(retranscribe: meeting.transcript.isEmpty)
                }
                .buttonStyle(.borderedProminent)
            }
        case .recorded:
            Button("Process recording") { run(retranscribe: true) }
                .buttonStyle(.borderedProminent)
        case .ready:
            EmptyView()
        }
    }

    private func progress(_ text: String) -> some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(text).foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var transcriptSection: some View {
        DisclosureGroup(isExpanded: $showTranscript) {
            Text(meeting.transcript)
                .font(.callout)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
        } label: {
            Label("Original transcript", systemImage: "text.quote")
                .font(.headline)
        }
        .padding()
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private func run(retranscribe: Bool) {
        Task { await MeetingProcessor.process(meeting, settings: settings, retranscribe: retranscribe) }
    }
}

// MARK: - Notes

struct NotesView: View {
    @Bindable var meeting: Meeting
    let notes: MeetingNotes
    @Binding var toast: String?
    @State private var addingReminders = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Card(title: "Summary", systemImage: "text.alignleft") {
                Text(notes.summary)
                    .textSelection(.enabled)
            }

            Card(title: "Action items", systemImage: "checklist") {
                if notes.actionItems.isEmpty {
                    Text("No action items were found.").foregroundStyle(.secondary)
                } else {
                    ForEach(Array(notes.actionItems.enumerated()), id: \.offset) { index, item in
                        ActionItemRow(item: item, isDone: doneBinding(index))
                        if index < notes.actionItems.count - 1 { Divider() }
                    }
                    Button {
                        addToReminders()
                    } label: {
                        Label(addingReminders ? "Adding…" : "Add to Reminders", systemImage: "bell.badge")
                    }
                    .buttonStyle(.bordered)
                    .disabled(addingReminders)
                    .padding(.top, 4)
                }
            }

            if !notes.decisions.isEmpty {
                Card(title: "Decisions", systemImage: "checkmark.seal") {
                    ForEach(notes.decisions, id: \.self) { d in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.decision)
                            if !d.madeBy.isEmpty || !d.timestamp.isEmpty {
                                Text([d.madeBy, d.timestamp].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            ExecutionPlanCard(plan: notes.executionPlan)

            if !notes.keyPoints.isEmpty {
                Card(title: "Key points", systemImage: "list.bullet") {
                    BulletList(items: notes.keyPoints)
                }
            }

            if !notes.openQuestions.isEmpty {
                Card(title: "Open questions", systemImage: "questionmark.bubble") {
                    BulletList(items: notes.openQuestions)
                }
            }
        }
    }

    private func doneBinding(_ index: Int) -> Binding<Bool> {
        Binding(
            get: { meeting.completedActionIndices.contains(index) },
            set: { done in
                if done {
                    if !meeting.completedActionIndices.contains(index) {
                        meeting.completedActionIndices.append(index)
                    }
                } else {
                    meeting.completedActionIndices.removeAll { $0 == index }
                }
            }
        )
    }

    private func addToReminders() {
        addingReminders = true
        Task {
            defer { addingReminders = false }
            do {
                let count = try await RemindersExporter.add(notes.actionItems, meetingTitle: notes.title)
                toast = "Added \(count) reminder\(count == 1 ? "" : "s")"
            } catch {
                toast = error.localizedDescription
            }
        }
    }
}

struct ActionItemRow: View {
    let item: ActionItem
    @Binding var isDone: Bool
    @State private var showSource = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                isDone.toggle()
            } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isDone ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? "Mark not done" : "Mark done")

            VStack(alignment: .leading, spacing: 4) {
                Text(item.task)
                    .strikethrough(isDone)
                    .foregroundStyle(isDone ? Color.secondary : Color.primary)
                HStack(spacing: 8) {
                    PriorityTag(priority: item.priority)
                    Label(item.owner.isEmpty ? "Unassigned" : item.owner, systemImage: "person")
                        .foregroundStyle(item.owner.isEmpty ? Color.orange : Color.secondary)
                    if !item.dueDate.isEmpty {
                        Label(item.dueDate, systemImage: "calendar")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if !item.sourceQuote.isEmpty {
                    Button(showSource ? "Hide source" : "Show what was said") {
                        showSource.toggle()
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    if showSource {
                        Text("\(item.timestamp.isEmpty ? "" : "[\(item.timestamp)] ")\"\(item.sourceQuote)\"")
                            .font(.caption)
                            .italic()
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}

struct PriorityTag: View {
    let priority: String

    private var color: Color {
        switch priority {
        case "high": return .red
        case "medium": return .orange
        default: return .gray
        }
    }

    var body: some View {
        Text(priority.capitalized)
            .font(.caption2.bold())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

struct ExecutionPlanCard: View {
    let plan: ExecutionPlan

    var body: some View {
        Card(title: "Execution plan", systemImage: "map") {
            if !plan.objective.isEmpty {
                Text(plan.objective).font(.callout.weight(.semibold))
            }
            ForEach(Array(plan.phases.enumerated()), id: \.offset) { index, phase in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(index + 1). \(phase.name)").font(.subheadline.bold())
                        if !phase.timeframe.isEmpty {
                            Text(phase.timeframe)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    BulletList(items: phase.steps)
                    if !phase.owners.isEmpty {
                        Label(phase.owners.joined(separator: ", "), systemImage: "person.2")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 4)
            }
            if !plan.risks.isEmpty {
                Text("Risks").font(.subheadline.bold()).padding(.top, 6)
                ForEach(plan.risks, id: \.self) { r in
                    VStack(alignment: .leading, spacing: 2) {
                        Label(r.risk, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                        Text("Mitigation: \(r.mitigation)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if !plan.successMetrics.isEmpty {
                Text("Success metrics").font(.subheadline.bold()).padding(.top, 6)
                BulletList(items: plan.successMetrics)
            }
            if !plan.nextCheckIn.isEmpty {
                Label("Next check-in: \(plan.nextCheckIn)", systemImage: "calendar.badge.clock")
                    .font(.callout)
                    .padding(.top, 6)
            }
        }
    }
}

// MARK: - Building blocks

struct Card<Content: View>: View {
    let title: String
    let systemImage: String
    var tint: Color = .accentColor
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .foregroundStyle(tint)
            content
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct BulletList: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•")
                    Text(item).textSelection(.enabled)
                }
            }
        }
    }
}
