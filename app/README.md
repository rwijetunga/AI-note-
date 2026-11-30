# Sitha: iPhone + Mac app

A native SwiftUI app (one codebase, two targets) that records meetings in **Sinhala, English or both**, then gives you:

- an **English summary** (bottom line first)
- **action items** with owner, due date and priority, each linked to the exact words that were said
- an **execution plan**: phases, owners, risks, success metrics and the next check-in
- one-tap **share** (WhatsApp, Mail, Notes and others) and **Add to Reminders** (syncs to iPhone, Mac and Watch)

```
Record / import audio ──► ElevenLabs Scribe or OpenAI (speech → text, speaker labels)
                      ──► Claude (English notes + action items + plan, as structured JSON)
                      ──► Saved on device (SwiftData) · Share · Reminders
```

---

## What you need

| Item | Notes |
|---|---|
| Mac with **Xcode 16 or newer** | Free from the Mac App Store |
| iPhone on **iOS 17+**, Mac on **macOS 14+** | |
| Apple ID | Free works (app must be re-installed every 7 days). The $99/yr Apple Developer Program removes that limit and enables TestFlight. |
| **Anthropic API key** | [console.anthropic.com](https://console.anthropic.com/settings/keys): Claude writes the notes |
| **ElevenLabs** *or* **OpenAI** API key | [ElevenLabs](https://elevenlabs.io/app/settings/api-keys) (recommended: speaker labels, long files) or [OpenAI](https://platform.openai.com/api-keys) (files up to 25 MB, about 90 minutes) |

## Build & install (about 10 minutes)

1. **Generate the Xcode project**
   ```bash
   brew install xcodegen        # one-time
   cd app
   xcodegen                     # creates Sitha.xcodeproj
   open Sitha.xcodeproj
   ```
2. **Signing**: in Xcode, click the *Sitha* project, then for **each** target (`Sitha_iOS`, `Sitha_macOS`):
   - *Signing & Capabilities* → **Team** → pick your Apple ID (add it under Xcode → Settings → Accounts if needed)
   - Change **Bundle Identifier** to something unique, e.g. `com.yourname.sitha`
3. **Run on your Mac**: choose scheme **Sitha_macOS** → *My Mac* → press **⌘R**.
4. **Run on your iPhone**:
   - Connect the iPhone by cable (or the same Wi-Fi after the first time) and tap *Trust*.
   - On the iPhone: *Settings → Privacy & Security → Developer Mode → On* (it restarts).
   - In Xcode choose scheme **Sitha_iOS**, select your iPhone, press **⌘R**.
   - First launch only: *Settings → General → VPN & Device Management → trust your Apple ID*.
5. **In the app** open **Settings** (⚙️ on iPhone, **⌘,** on Mac) and paste your keys. They are stored in the Keychain.

> No Homebrew? In Xcode: *File → New → Project → Multiplatform → App*, name it **Sitha**, delete the generated `ContentView.swift` and `SithaApp.swift`, then drag the `Sitha/` folder into the project. Add the **Microphone** and **Reminders** usage descriptions under the target's *Info* tab. On macOS, also enable *App Sandbox → Audio Input, Outgoing Connections, User Selected Files (Read Only), Calendars*.

## Using it

1. Tap **Record** (or **⌘R** on Mac). Recording continues with the iPhone locked.
2. Tap **Stop**. The app transcribes the audio, then writes the notes. A 1-hour meeting usually takes 1–3 minutes.
3. Review the notes. Tap **"Show what was said"** under any action item to check it against the original Sinhala, and tick items off as they're done.
4. **Share** sends the notes as formatted text (great for WhatsApp groups), and **Add to Reminders** pushes the action items with due dates.
5. You can also **import** WhatsApp voice notes or any audio file (m4a, mp3, wav, ogg).

**Tips for better Sinhala results**
- Add team names, clients and places under *Settings → Names & terms*. This fixes the most common spelling errors.
- Leave *Language* on **Auto-detect** for mixed speech.
- Try the same meeting with both providers (**More → Re-transcribe audio**) and keep whichever handles your team's Sinhala best. This is the Phase 0 benchmark from the [blueprint](../docs/BLUEPRINT.md) in your pocket.

## Rough running costs

| Step | Approximate cost per 1-hour meeting |
|---|---|
| Claude Opus 5.5 notes | about USD 0.20–0.40 (Sonnet 5.5 about half) |
| Transcription | Check current ElevenLabs / OpenAI pricing for your plan |

These are estimates based on Claude's per-token list prices and a typical transcript length. Check your provider dashboards after a few real meetings.

## Code map

| File | Role |
|---|---|
| `Sitha/App/SithaApp.swift` | App entry; SwiftData store; macOS Settings window |
| `Sitha/Models/Meeting.swift` | Persisted meeting (audio, transcript, notes, status) |
| `Sitha/Models/MeetingNotes.swift` | Notes structure, JSON schema sent to Claude, Markdown export |
| `Sitha/Services/AudioRecorder.swift` | 16 kHz mono AAC recording with level meter |
| `Sitha/Services/Transcription.swift` | ElevenLabs Scribe + OpenAI transcription clients |
| `Sitha/Services/ClaudeAnalyzer.swift` | Claude Messages API call (structured output, refusal fallback) |
| `Sitha/Services/MeetingProcessor.swift` | Pipeline: transcribe → analyse → save |
| `Sitha/Services/RemindersExporter.swift` | Action items → Apple Reminders |
| `Sitha/Services/AppSettings.swift`, `Keychain.swift` | Preferences and secure key storage |
| `Sitha/Views/*` | SwiftUI screens (list, recorder, meeting detail, settings) |

## Privacy

- Audio and notes are stored **only on your device** (inside the app's Application Support folder).
- Audio is sent to your chosen transcription provider, and the transcript is sent to Anthropic.
- API keys sit in the Keychain. This is fine for **personal use**. Before giving the app to other people, move the API calls behind your own server so your keys aren't shipped inside the app.
- Always tell participants they're being recorded (Sri Lanka's PDPA and common courtesy both expect it).

## Troubleshooting

| Problem | Fix |
|---|---|
| "Untrusted Developer" on iPhone | Settings → General → VPN & Device Management → trust |
| App stops opening after a week | Free Apple ID limit: press ⌘R in Xcode again (or join the Developer Program) |
| "API key was rejected (HTTP 401)" | Re-paste the key in Settings, with no spaces |
| HTTP 400 mentioning `model_id` | Your ElevenLabs plan may use another model name. Set *Settings → Model ID* (e.g. `scribe_v1`) |
| OpenAI "25 MB" error | Use ElevenLabs for meetings longer than about 90 minutes |
| Build error after an Xcode update | Open an issue with the error text. The code targets Swift 5 language mode on Xcode 16+ |

## Roadmap ideas

- Live captions while recording (streaming speech-to-text)
- Sinhala-language version of the notes for staff
- Google Calendar / Asana export
- Ask questions across all past meetings
- Home-screen and Lock Screen widget: "Record meeting"
