# Product Blueprint — Bilingual AI Meeting Notes (Sinhala + English)

> Working name: **"Sitha"** (සිත, "mind") — swap at will.
> Status: Concept / pre-MVP · Last updated: 2026-11-30

---

## 0. Bottom line

- **The product:** record or join a conversation spoken in Sinhala, English, or the usual mix of both ("Singlish"). Output: an **English summary**, **action items with owners and dates**, and an **execution plan** that can be pushed to Calendar, WhatsApp, Asana, and similar tools.
- **The moat is the speech-recognition layer, not the LLM.** Summarizing is a solved problem. Accurate Sinhala-English *code-switched* speech recognition is not: no public annotated code-switched corpus exists ([2026 review](https://arxiv.org/pdf/2610.05681)). Whoever owns that data owns the market.
- **Key design decision:** do **not** chain *transcribe → translate → summarize*. Transcribe in the native mixed script, then let a strong LLM read that and write the English output directly. Every extra hop compounds errors.
- **Go-to-market wedge:** Sri Lankan SMEs, NGOs, and professional services firms, where meetings drift between languages and nobody takes notes. Sell on WhatsApp, because that's where action items actually get shared.

---

## 1. Problem & users

| Persona | Pain | What they pay for |
|---|---|---|
| SME owner / manager (Colombo, Kandy, Galle) | Meetings in Singlish, no written record, tasks forgotten | Reliable action items on WhatsApp |
| NGO / development-sector program officer | Field interviews in Sinhala, donor reports must be in English | Sinhala audio → English report |
| Lawyers, accountants, consultants | Client calls are billable and must be documented | Accurate minutes, privacy, export |
| Government / local councils | Minutes required by law, often handwritten | Formal minutes templates |
| Diaspora family businesses | Cross-border calls with mixed language | Simple summaries |

**Why existing tools fall short:** Otter, Fireflies, Granola, and similar tools are built English-first. Several transcription APIs now *list* Sinhala, but mixed-language accuracy is unproven and none of them produces Sri Lanka-native outputs (WhatsApp-first sharing, formal Sinhala minutes formats, LKR billing).

---

## 2. Core user flow

```
 Capture ──► Transcribe ──► Understand ──► Act
 (live/upload)  (si+en ASR)   (LLM: summary,    (push tasks, calendar,
                               actions, plan)    WhatsApp, export)
```

1. **Capture:** mobile app records an in-person meeting, a bot joins Zoom, Google Meet, or Teams, or the user uploads an audio file or WhatsApp voice note.
2. **Live transcript** (optional): rolling captions shown in the original language.
3. **Post-meeting** (about 1–3 minutes after the meeting ends):
   - English **executive summary** (BLUF style)
   - **Decisions** made
   - **Action items:** task · owner · due date · confidence · source timestamp
   - **Execution plan:** tasks grouped into phases, with dependencies, risks, and next check-in
   - **Open questions / parking lot**
4. **Review & edit:** tap any bullet to jump to the audio clip and the original Sinhala text it came from. This is the trust feature.
5. **Distribute:** WhatsApp message, email, PDF/DOCX, Google Calendar events, Asana/Notion/ClickUp tasks.

---

## 3. Feature map

### MVP (must-have)
- Record, upload, and WhatsApp voice-note import
- Sinhala + English + code-switched transcription with speaker diarization
- English summary, decisions, action items
- Execution plan (phases, owners, deadlines, risks)
- Click-through from any output to its source quote and timestamp
- Share via WhatsApp / email / PDF
- Speaker naming ("Speaker 2 = Nimal"), remembered across meetings

### V2 (differentiators)
- Meeting bots for Zoom, Meet, and Teams
- Output in **Sinhala** as well as English, for staff-facing notes
- Custom vocabulary (company names, product names, local place names)
- Templates: board minutes, sales call, client intake, NGO field interview, council minutes
- "Ask your meetings" chat across history (RAG)
- Follow-up nudges: "Kasun's task is due tomorrow, send a reminder?"

### V3 (expansion)
- **Tamil** (completes Sri Lanka's three-language market and opens the South India/Tamil diaspora)
- On-device / offline mode for sensitive or low-connectivity settings
- Team analytics: decision velocity, overdue tasks per person
- API / white-label for banks, telcos, and BPOs

---

## 4. System architecture

```mermaid
flowchart LR
  subgraph Client
    A[Mobile app<br/>React Native / Flutter] 
    B[Web app<br/>Next.js]
    C[Meeting bot<br/>Zoom/Meet/Teams]
    W[WhatsApp Business API<br/>voice notes in / notes out]
  end

  subgraph Ingest
    G[API Gateway + Auth]
    S[(Object storage<br/>encrypted audio)]
    Q[[Job queue]]
  end

  subgraph Speech["Speech pipeline"]
    V[VAD + chunking]
    D[Diarization<br/>pyannote]
    L[Language ID per segment]
    R[ASR router<br/>si / en / mixed]
    N[Normalizer<br/>script, numbers, names]
  end

  subgraph Intelligence
    M[LLM orchestrator<br/>Claude]
    X[Structured extraction<br/>JSON schema]
    P[Planner<br/>execution strategy]
    E[(Vector DB<br/>meeting memory)]
  end

  subgraph Actions
    I[Integrations<br/>Calendar, Gmail, Asana,<br/>Notion, Slack, WhatsApp]
  end

  A & B & C & W --> G --> S --> Q --> V --> D --> L --> R --> N --> M
  M --> X --> P --> I
  M <--> E
```

### 4.1 Speech pipeline (the hard part)

| Stage | What it does | Recommended approach |
|---|---|---|
| VAD + chunking | Removes silence, cuts audio into 15–30 s segments at pauses | Silero VAD |
| Diarization | Works out who spoke when | pyannote 3.x (self-hosted) or the ASR vendor's built-in diarization |
| Language ID | Tags each segment si / en / mixed | Use the ASR's own language ID; fall back to a small classifier |
| ASR | Speech → text | **Router pattern:** send each segment to the best engine (see 4.2) |
| Normalization | Unifies script (Sinhala Unicode vs romanized "Singlish"), numbers, dates, names | Rules plus a small LLM pass with a per-org glossary |

### 4.2 ASR options — benchmark before you commit

| Option | Type | Sinhala | Code-switch | Notes |
|---|---|---|---|---|
| Google Cloud Speech-to-Text | API | `si-LK` code exists ([docs](https://cloud.google.com/dotnet/docs/reference/Google.Cloud.Speech.V1/3.1.0/Google.Cloud.Speech.V1.LanguageCodes.Sinhala)) | Unverified | Check Chirp-model coverage specifically |
| AssemblyAI | API | Listed ([page](https://www.assemblyai.com/languages/sinhala)) | Unverified | Real-time + batch, 99+ languages |
| Gladia | API | Listed ([page](https://www.gladia.io/product/languages/sinhala)) | Vendor *claims* code-switching | Test this claim first |
| Whisper (fine-tuned) | Self-host | Community fine-tunes reach about 22% WER on Sinhala ([example](https://huggingface.co/seniruk/whisper-medium-si)) | Weak zero-shot | Best long-term path: fine-tune on your own data |
| Gemini / GPT-4o-class audio LLMs | API | Generally supported | Often good on mixed speech | Higher cost, less timestamp precision |

**Recommendation:** in Phase 0, collect 5–10 hours of real Sri Lankan meeting audio (with consent), hand-label 2 hours, and score every vendor on **WER, mixed-segment WER, and diarization error**. Choose the top two for the router. Plan to fine-tune your own Whisper-family model once you have 200+ hours of user-consented, corrected transcripts. The data flywheel *is* the business.

### 4.3 Intelligence layer (LLM)

Use **Claude** (Sonnet-class for cost and speed on every meeting, Opus-class for long or high-stakes meetings and the planner) with **structured JSON output**.

**Pass 1: Clean & segment.** Fix obvious ASR errors using context and the org glossary. Keep the original language. Mark low-confidence spans.

**Pass 2: Extract** (one call, strict schema):
```json
{
  "summary_bluf": "string",
  "key_points": ["string"],
  "decisions": [{"text": "", "made_by": "", "source_ts": "00:12:40"}],
  "action_items": [{
    "task": "", "owner": "", "due": "YYYY-MM-DD|null",
    "priority": "high|med|low", "confidence": 0.0,
    "source_quote_original": "", "source_ts": ""
  }],
  "open_questions": [""],
  "sentiment_flags": [""]
}
```

**Pass 3: Plan execution strategy.**
- **Inputs:** action items, decisions, any org context (team, past meetings from the vector DB)
- **Output:** phases (Now / Next / Later, or week-by-week), dependency order, owner workload check, risks with mitigations, success metrics, and the next check-in date
- Uses a "critic" self-check: are there tasks without owners, deadlines that conflict, or a single person overloaded?

**Guardrails**
- Every claim must cite a timestamp, which enables click-through verification and reduces hallucination
- Owners and dates are **never invented**: a missing value becomes `null` and the user is asked to fill it
- Sinhala relative dates ("ලබන සතියේ" = "next week", "හෙට" = "tomorrow") are resolved against the meeting date

---

## 5. Data model (core)

```
Organization ─┬─ User ─┬─ Membership(role)
              │        └─ VoiceProfile (opt-in)
              ├─ Glossary(term, variants[], language)
              └─ Meeting ─┬─ AudioAsset (encrypted, retention policy)
                          ├─ Speaker (label → person)
                          ├─ Segment (ts_start, ts_end, speaker, lang, text_raw, text_norm, confidence)
                          ├─ Summary (version, model, json)
                          ├─ ActionItem (task, owner, due, status, source_segment_id, external_ref)
                          ├─ Plan (phases json, risks json)
                          └─ Share (channel, recipient, sent_at)
```

---

## 6. Recommended tech stack

| Layer | Pick | Why |
|---|---|---|
| Mobile | React Native (Expo) or Flutter | One codebase; background audio recording |
| Web | Next.js + Tailwind | Fast to build; SEO for marketing pages |
| Backend API | Python (FastAPI) | The speech/ML ecosystem is Python |
| Jobs | Celery/Redis or Temporal | Long, retryable audio jobs |
| DB | Postgres (+ pgvector) | One DB for relational data and embeddings at MVP scale |
| Storage | S3/GCS with KMS encryption | Audio is sensitive |
| GPU (self-hosted ASR) | Modal / RunPod / GCP L4 | Pay per second while volume is low |
| Hosting region | Singapore or Mumbai | Low latency to Sri Lanka; check data-residency needs |
| Auth | Clerk / Supabase Auth | Phone-number OTP matters in Sri Lanka |
| Messaging | WhatsApp Business Cloud API | Primary distribution channel |

---

## 7. Privacy, security & compliance

- **Sri Lanka Personal Data Protection Act No. 9 of 2022:** lawful basis, consent, data-subject rights, cross-border transfer rules. *Check the current enforcement timeline and Data Protection Authority guidance with local counsel; phased commencement dates have shifted.*
- GDPR applies for diaspora or EU clients.
- **Recording consent:** audible or visible "this meeting is being recorded" notice, and a consent banner when the bot joins.
- Encryption in transit and at rest. Per-org retention (e.g., delete audio after 30 days, keep text).
- **No training on customer data without explicit opt-in.** Make this a paid-tier *benefit* ("contribute your data, get a discount") rather than a hidden clause.
- Enterprise roadmap: SSO, audit logs, SOC 2 Type I.

---

## 8. Business model

| Tier | Price (indicative) | Limits | Target |
|---|---|---|---|
| Free | 0 | 3 meetings / month, 30 min each | Viral top of funnel |
| Pro | about USD 8–12 / mo (LKR equivalent) | 20 hrs / mo, WhatsApp + exports | Freelancers, managers |
| Team | about USD 15–20 / seat / mo | Shared memory, integrations, templates | SMEs, NGOs |
| Enterprise / API | Custom | SSO, on-prem / VPC, SLAs | Banks, telcos, government, BPOs |

**Unit economics to watch** (rough formula, to be validated in Phase 0):

$$
\text{COGS per meeting-hour} = C_{\text{ASR}} + C_{\text{diarize}} + C_{\text{LLM}} + C_{\text{storage}}
$$

Keep COGS under 20% of revenue per user-hour. Prompt caching, batching, and Sonnet-by-default are the main levers.

**Highest-probability revenue paths, ranked:**
1. **B2B Team plans for SMEs and professional services.** Clear ROI, and buyers already pay for Microsoft/Google.
2. **NGO / development sector.** Recurring need for Sinhala-to-English reports, and grant budgets exist.
3. **Telco bundling** (e.g., a partnership with a Sri Lankan mobile operator). Distribution at scale, carrier billing removes card friction.
4. **API licensing** to call centers and banks for Sinhala call analytics. Highest ACV, longest sales cycle.

---

## 9. Execution strategy & roadmap

| Phase | Weeks | Goal | Deliverables | Exit criteria |
|---|---|---|---|---|
| **0. Validate** | 0–4 | Prove ASR quality and demand | 10–20 customer interviews; 5–10 hrs consented audio; vendor benchmark; landing page + waitlist | Mixed-speech WER under about 30% on best vendor; 200+ waitlist signups |
| **1. MVP** | 5–12 | Working upload → summary → actions loop | Web + Android app, upload/record, router ASR, Claude extraction, WhatsApp/PDF share | 20 design partners using it weekly |
| **2. Beta** | 13–20 | Retention and trust | Meeting bots, speaker memory, glossary, click-to-source, Calendar/Asana integrations, paid Pro | Week-4 retention ≥ 40%; first 50 paying users |
| **3. Launch** | 21–28 | Revenue | Team tier, templates, Sinhala output, iOS, referral loop | USD 5k MRR; NPS ≥ 40 |
| **4. Moat** | 29–52 | Defensibility | Fine-tuned in-house si-en ASR on opted-in data; Tamil; enterprise/API | Own ASR beats best vendor on internal benchmark; first enterprise contract |

### Team (lean)
- 1 × full-stack / mobile engineer
- 1 × ML / speech engineer (Sinhala-speaking is a big plus)
- 1 × founder covering product + sales
- Part-time: Sinhala transcription annotators (university partnerships, e.g., UCSC or Moratuwa NLP groups)

### Growth playbook
- **WhatsApp-native virality:** every shared summary carries "Notes by Sitha, try free". The product markets itself in every group chat.
- **Content:** short Sinhala/English TikTok and Reels demos ("watch a 40-min Singlish meeting become 5 action items").
- **Partnerships:** chambers of commerce, SLASSCOM, accounting firms, NGO consortia.
- **Founder-led sales** to 20 design partners, converted to case studies.

---

## 10. KPIs

| Area | Metric | Target (beta) |
|---|---|---|
| Quality | Mixed-segment WER | < 25% |
| Quality | Action-item precision / recall (vs human labels) | ≥ 85% / ≥ 80% |
| Quality | % summaries edited heavily by user | < 15% |
| Engagement | Meetings / active user / week | ≥ 2 |
| Engagement | Share rate (summary sent to others) | ≥ 50% |
| Retention | Week-4 retention | ≥ 40% |
| Revenue | Free → paid conversion | 4–6% |
| Cost | COGS / meeting-hour | Track weekly; < 20% of ARPU-hour |

---

## 11. Top risks & mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Code-switched ASR accuracy too low | High | High | Benchmark first; router; human-in-the-loop correction feeds fine-tuning |
| Big players add good Sinhala support | Medium | High | Win on local workflow (WhatsApp, templates, Sinhala minutes, LKR billing) and own data |
| Consent / privacy incident | Low–Med | Very high | Consent UX, encryption, retention defaults, PDPA review |
| LLM hallucinated owners or dates | Medium | High | Schema with `null`s, mandatory citations, user confirmation step |
| Willingness to pay (price sensitivity) | Medium | Medium | Telco bundling, local pricing, team plans paid by employers |
| Noisy audio (fans, traffic, phones on tables) | High | Medium | Noise suppression (RNNoise/DeepFilterNet), mic guidance in app |

---

## 12. Immediate next steps (this week)

1. Interview 10 target users and ask how they handle meeting notes today.
2. Record 5 real (consented) Singlish meetings, then run them through Google STT, AssemblyAI, Gladia, and one audio-LLM.
3. Hand-score the results and pick the ASR router candidates.
4. Prototype the Claude extraction prompt on those transcripts and measure action-item precision.
5. Build the landing page and waitlist, and post a demo video.

---

### Sources
- [ASR for Low-Resource Sinhala: Critical Review (arXiv, 2026)](https://arxiv.org/pdf/2610.05681): confirms no public Sinhala-English code-switched speech corpus exists; recommends 20–30 hrs as a starting benchmark.
- [Google Cloud Speech `si-LK` language code](https://cloud.google.com/dotnet/docs/reference/Google.Cloud.Speech.V1/3.1.0/Google.Cloud.Speech.V1.LanguageCodes.Sinhala): shows Sinhala is a recognized code in Google's API.
- [AssemblyAI Sinhala](https://www.assemblyai.com/languages/sinhala): vendor offering real-time and batch Sinhala transcription.
- [Gladia Sinhala](https://www.gladia.io/product/languages/sinhala): vendor claiming Sinhala code-switching support (marketing, unverified).
- [whisper-medium-si (Hugging Face)](https://huggingface.co/seniruk/whisper-medium-si): community fine-tune reporting about 22% WER, a realistic open-source baseline.
- [Code-switching ASR under the lens (arXiv)](https://arxiv.org/pdf/2509.24310): warns that fine-tuning only on code-switched data can degrade monolingual accuracy.
