import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                SecureField("Anthropic API key", text: $settings.anthropicKey)
                Picker("Model", selection: $settings.claudeModel) {
                    ForEach(ClaudeModelOption.all) { option in
                        Text(option.label).tag(option.id)
                    }
                }
                Link("Get a Claude API key", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
                    .font(.footnote)
            } header: {
                Text("Claude: summaries, actions and plans")
            }

            Section {
                Picker("Provider", selection: $settings.provider) {
                    ForEach(TranscriptionProvider.allCases) { p in
                        Text(p.displayName).tag(p)
                    }
                }
                switch settings.provider {
                case .elevenLabs:
                    SecureField("ElevenLabs API key", text: $settings.elevenLabsKey)
                    TextField("Model ID", text: $settings.elevenLabsModel)
                        .autocorrectionDisabled()
                case .openAI:
                    SecureField("OpenAI API key", text: $settings.openAIKey)
                    TextField("Model ID", text: $settings.openAIModel)
                        .autocorrectionDisabled()
                }
                Picker("Language", selection: $settings.languageHint) {
                    ForEach(LanguageHint.allCases) { hint in
                        Text(hint.displayName).tag(hint)
                    }
                }
                Link("Get a \(settings.provider == .elevenLabs ? "ElevenLabs" : "OpenAI") API key",
                     destination: settings.provider.keyURL)
                    .font(.footnote)
            } header: {
                Text("Transcription: speech to text")
            } footer: {
                Text("Tip: run the same meeting through both providers (Re-transcribe) to see which handles your team's Sinhala best.")
            }

            Section {
                TextField("Your name", text: $settings.userName)
                TextField("Names & terms (comma separated)", text: $settings.glossary, axis: .vertical)
                    .lineLimit(2...5)
            } header: {
                Text("Personalise")
            } footer: {
                Text("e.g. Nimal, Kasun, Dialog, Sampath Bank, Kandy branch. These help fix spelling of names and places.")
            }

            Section {
                Text("API keys are stored in your device's Keychain. Audio goes to your chosen transcription provider and the transcript goes to Anthropic for analysis. Tell people when you're recording.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Privacy")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        #endif
    }
}
