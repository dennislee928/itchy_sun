# Plan: four mobile apps from `.ignore/ref.txt` (Flutter monorepo in `itch/`)

## Context
`itch/` is an empty git repo with no commits yet. `.ignore/ref.txt` lists four ranked app ideas. You chose to build **all four, in the order B → C → A → D**, as a **Flutter monorepo with thin native Swift/Kotlin modules** (Flutter 3.47.9 is installed). The goal is to check the reference against real-world facts, then build each app in phases, with a feasibility spike first wherever a key claim is unproven.

## 1. Review of ref.txt
**Structure problems**
- Lines 27–51 duplicate lines 1–25 exactly. Keep one copy.
- The column headers are missing. Each row has 4 criteria scores (0–5) and a total, but the criteria have no names. The arithmetic does check out: B 5+4+5+4=18, C 5+4+5+3=17, A 5+4+2+5=16. In A, the "↓2" on criterion 3 explains its total dropping from 18 to 16.
- The rank numbers are out of place: "2", "3" and "4" sit just before the next idea's title, and rank 1 is missing before B.
- **D has no scores or verdict.** It is unassessed.

**Claims checked against current sources**
| Idea | Claim | Finding | Status |
|---|---|---|---|
| A | TDX commute data | Real (MOTC). Needs a member account and Client ID/Secret (max 3 keys). Since 2024-04-29, call quotas depend on the subscription plan. The token endpoint allows 20 calls per minute per IP. | ✅, but the **secret cannot ship in the app, so a proxy is required** |
| A | "Public real-time headcount" | **There is no open-data API.** data.gov.tw only has yearly static CSVs. Taipei sports centers (Zhongzheng, Daan, Shilin, Beitou, …) do show gym and pool counts against capacity on their own websites, labelled "updated every minute" (one page last showed an update time of 2024-05). | ⚠️ Scraping websites, with terms-of-service and fragility risk. Confirms ref's "venue partnerships" bottleneck |
| A | Historical baseline for independent venues / crowdsourcing | Needs a backend and users, so a cold-start problem | ⚠️ matches ref's ↓2 |
| B | Screenless trigger on iOS | `AudioRecordingIntent` exists. Developer forums report that **starting** a recording from the background, the Action Button or the lock screen fails unless the session began in the foreground. | ⚠️ **Highest risk; spike first** |
| B | On-device speech-to-text | iOS 26 `SpeechAnalyzer` runs on-device, but its model may need downloading, it has no custom-vocabulary hints, and it doesn't run in the Simulator. zh-TW support is unverified. | ⚠️ spike |
| B | Android background mic | Not verified. Android 14+ limits starting a microphone foreground service from the background; MediaSession media-button capture is the likely route. | ❓ spike |
| C | Security data sources | NVD API 2.0: 5 requests/30 s without a key, 50 with one. The key is **tied to the requester and can't be shared**, so it can't be embedded in a client. Your `vuln-sentinel` (Rust) already collects NVD, OSV, GHSA, EUVD and more each day. | ✅ "data source fully controllable" holds: **reuse vuln-sentinel** |
| C | Spaced repetition | FSRS-6 has maintained libraries: Dart `fsrs` 2.x (MIT) and `ts-fsrs`. | ✅ |
| D | Garmin sleep backup | Garmin writes sleep, including stages since 2023, to Apple Health. It added Health Connect support around June 2025, but reportedly withholds some fields. The Garmin Health API is for business partners. | ✅ via HealthKit / Health Connect only |

**Conclusion:** The ranking holds. B is pure software, but its "screenless" core depends on OS limits, so the ref's feasibility score of 5 is optimistic until the spike passes. C is the lowest-risk build. A's real bottleneck is data access, not code. D is feasible through health aggregators and should be scored (suggested about 15) once its spike is done.

## 2. Monorepo layout
Use Dart pub workspaces (root `pubspec.yaml` with `workspace:`) plus `melos` for scripts.
```
itch/
  apps/capture   (B)  apps/signal (C)  apps/crowd (A)  apps/sleep (D)
  packages/
    core_storage     # drift (SQLite), migrations, export/backup
    core_ui          # theme, shared widgets, zh-TW/en l10n
    core_notify      # flutter_local_notifications, scheduling
    srs              # wraps pub `fsrs` (C; reusable for B review)
    intent_router    # rule-based text→intent classifier (B, reused by C tagging)
    native_bridge    # Pigeon-generated platform channels
  services/edge-proxy  # Cloudflare Worker (TS): TDX token proxy, scrape cache, feed relay
  docs/ideas.md        # cleaned, de-duplicated ref table with criteria + D scored
```
Shared choices: Riverpod for state, go_router for navigation, drift for storage, Pigeon for native calls, and `flutter_test` with integration_test for tests. Apps are local-first, with no accounts until a phase needs a backend.

## 3. Phases
**Phase 0, foundation:** set up the workspace, melos, lints, CI (`flutter analyze`, tests, Android and iOS build), `core_*` packages and `docs/ideas.md`.

**Phase 1, B "無螢幕快記" (screenless quick capture)**
- *Spike (go/no-go):* build a native iOS module where `AudioRecordingIntent` is triggered from the Action Button or Shortcuts with the phone locked, then test `SpeechAnalyzer` with zh-TW. On Android, build a foreground service with a microphone type, plus a MediaSession handler for headset or Bluetooth-remote buttons. Record what works on a real device.
- *Fallback if iOS background start fails:* the Action Button opens the app, which starts recording immediately with the screen dimmed to black. A Live Activity then handles stop and pause.
- *Features:* (1) Cycling: one press records, release or silence stops, the phone transcribes on-device, and an audio beep or TTS confirms. (2) Workout sets: button presses only, with no speech. Single press = +1 set, long press = next exercise. (3) Bedtime brain-dump: no screen at all, audio-only, with haptic or audio confirmation. (4) `intent_router` sorts each entry into a todo, journal, workout log or reminder using keyword rules first; an optional LLM step can come later. (5) A review screen in the morning.

**Phase 2, C "雜訊過濾＋弱點排程" (noise filter + weak-spot scheduling)**
- *Data:* extend `vuln-sentinel` to publish a daily JSON feed (static, through a GitHub Pages or R2 bucket). Add RSS/Atom (open source, markets) and GitHub releases using user-supplied tokens. No API keys go in the app.
- *Filtering:* per-user keyword, CWE, package and product watchlists. Score items by relevance and novelty, and merge duplicates by CVE or URL.
- *Study:* turn items or user notes into cards, schedule them with `srs` (FSRS), and send local push notifications at each review time. "Weak spot" = cards with high lapse counts get priority.

**Phase 3, A "人流＋通勤決策" (crowd + commute decisions)**
- *Spike:* confirm the sports-center pages are current, check their terms of service, and email the Taipei Department of Sports or the center operators to ask for a data feed.
- `edge-proxy` holds the TDX credentials and handles tokens, bus, MRT and YouBike endpoints, plus a cached poll of venue counts once a minute. You can reuse your `YouBike-Optimization` analysis for baselines.
- *App:* the user saves trips like "home → gym". The app shows "go now / wait N min" from the current headcount against the history for that weekday and hour, plus the commute ETA. A one-tap crowd report ("busy / ok / empty") covers independent venues.

**Phase 4, D "睡眠備援＋居家狀態" (sleep backup + home status)**
- *Spike:* read Garmin sleep via HealthKit (`health` package) and Health Connect on real devices, and list which fields actually arrive.
- *Backup:* when Garmin's night is missing, estimate sleep from other HealthKit/Health Connect sources, phone screen-off and charging periods, or a manual entry. Merge everything into one timeline that labels the source of each entry.
- *Status:* battery levels of connected Bluetooth devices and wearables, plus optional Home Assistant REST for home devices (fits your HOMELAB), with low-battery-before-bed alerts.

## Execution workflow (your instruction)
- Work through each phase autonomously as a todo list.
- **Commit when each task or todo is done.** Commits are small and conventional (`feat(capture): …`) and end with the Co-Authored-By line.
- **At the end of each phase:** check the phase against this plan, fix anything that doesn't match, update `docs/ideas.md`/spike notes, then **push** to `origin` (`github.com/dennislee928/itchy_sun`, branch `main`; the first push sets the upstream).
- Add `.gitignore` in the first commit: Flutter/Dart build output, `.ignore/`, `*.pem`, `.env`, and signing keys. The repo root is `itch/` and its parent dirs are untracked noise, so only stage paths inside `itch/`.
- A spike that fails triggers its documented fallback rather than stopping. Steps that need physical devices or accounts (TDX key, Apple signing, Garmin data) are marked "needs device/account" in the spike note, and the work continues.

## 4. Verification
- In every package: `melos run analyze && melos run test`. That covers unit tests for intent_router rules, the FSRS scheduling wrapper, feed dedupe and scoring, and sleep-merge logic.
- `integration_test` on a real iPhone (iOS 26) and an Android 14+ device for each app's main flow. Spikes B1, A1 and D1 are signed off only on physical devices; the Simulator can't run SpeechAnalyzer or the Action Button.
- Each spike produces a short findings note in `docs/spikes/`, which updates the scores in `docs/ideas.md`.
- `edge-proxy`: `wrangler dev` with contract tests against the TDX sandbox; confirm no secrets end up in the app bundle (`strings` on the built IPA/APK).

---
## Progress log
### Phase 0: done (2026-11-29)
- Pub workspace + melos 8 (`melos run analyze|test|format`), shared `analysis_options.yaml`, CI (`.github/workflows/ci.yml`).
- Packages: `intent_router` (17 tests), `srs` (5), `core_storage` (4), `core_notify` (5), `core_ui` (3).
- **Deviation:** `core_storage` is a drift/SQLite *JSON document store* (collection/id → JSON, `watch`, export/import) instead of per-app drift tables. This avoids build_runner codegen in four apps while keeping SQLite durability. Apps can add typed drift tables later if queries demand it.
- **Moved:** `native_bridge` (Pigeon) is created in Phase 1, together with its first consumer (capture triggers / speech).

### Phase 1 (B, `apps/capture`): done (2026-11-29)
- `native_bridge` (Pigeon): iOS App Intents handoff, Android QS tile + shortcuts, on-device speech capability probe.
- `apps/capture`: ride / workout / night / review modes, `CaptureFlow` (listen → route → store → speak), `WorkoutSession` counter, BT-remote keys, reminders via `core_notify` with quiet hours.
- Tests: native_bridge 3, capture 19. iOS no-codesign build verified locally; Android build in CI.
- Spike B1 → `docs/spikes/B1-screenless-trigger.md` (fallback design, device checklist). B re-scored 18 → 17.
- **Deferred:** the iOS Live Activity (stop/pause from the lock screen) needs a Widget Extension target, best added in Xcode. **Dropped:** the Android microphone foreground service; capture runs only while the app is in the foreground (black screen), which avoids Android 14+ background-start limits.

### Phase 2 (C, `apps/signal`): done (2026-11-29)
- Sources: vuln-sentinel `reports/{date}.json` (with yesterday fallback and an optional bearer token for a private ops repo), CISA KEV (30-day window), RSS/Atom including GitHub `releases.atom`. Per-source failures are reported, not fatal.
- Filtering: canonical CVE/GHSA ids, URL normalisation, alias-based dedupe (an advisory and a blog post about it merge), watchlist matching (packages/products/CWEs/keywords/muted/min CVSS), relevance × freshness (3-day half-life) with a noise gate.
- Study: FSRS cards from advisories or notes, weak spots first, review notifications coalesced outside quiet hours.
- Tests: 18 (domain, data with MockClient, widgets). iOS build verified.
- **Deviation:** no change to `vuln-sentinel` was needed, because it already writes the daily JSON the app reads. NVD is kept server-side by design (its key can't be shared).
- **Fix (affects Phase 1):** `flutter_local_notifications` is pinned to ^22 (compileSdk 36) and core-library desugaring is on, so the CI Android build passes.

### Phase 3 (A, `apps/crowd` + `services/edge-proxy`): done (2026-11-29)
- Spike A1 → `docs/spikes/A1-venue-crowd-data.md`: Shilin is server-rendered (live), Daan is a JS shell, there's no open-data API, and the robots/terms situation is recorded. A data-access email is drafted (sending it is the owner's call).
- `edge-proxy` (Cloudflare Worker): `/venues` (live counts with a 60 s Cache API entry, forecast, report estimate), `POST /reports` (salted-IP rate limit, 2 h TTL), `/tdx/*` allow-listed passthrough with an OIDC token cache. 10 node tests, tsc clean, bundles at 9.9 KiB, CI job added.
- `apps/crowd`: proxy mode with automatic direct-mode fallback; direct mode reads only server-rendered venues; a local hour-of-week baseline; trips → `decide()` (arrival-time occupancy = forecast + decaying live anomaly). 16 tests, iOS build verified.
- **Deviation:** counts are fetched on request and cached 60 s, and the baseline cron runs every 10 min instead of a 1-min poll (KV free tier ≈1000 writes/day). **Not reused:** `YouBike-Optimization` is a station-demand ML pipeline and doesn't fit venue baselines.
- **Needs owner:** TDX account and secrets, a KV namespace id, `wrangler deploy`, and sending the venue-data email.

### Phase 4 (D, `apps/sleep`): done (2026-11-29)
- Spike D1 → `docs/spikes/D1-garmin-sleep-sources.md`. D scored provisionally at 15.
- `apps/sleep`: HealthKit/Health Connect gateway (sleep stages + steps), priority merge with bounded gap filling, steps-gap estimate, Garmin-missed flag, manual entry, source-coloured 18:00→18:00 timeline.
- Status: phone battery (new `native_bridge.DeviceHostApi`), Home Assistant batteries + charging, low-battery banner, bedtime reminders for 7 days ahead.
- Platform: HealthKit entitlement + usage strings; Health Connect permissions, rationale intent, `FlutterFragmentActivity`, minSdk 26.
- Tests: 13. iOS build verified. Whole repo: 103 Dart tests in 11 packages + 10 Worker tests.
- **Pinned:** `health` to 13.3.x (14.x needs compileSdk 37, like flutter_local_notifications 23).
- **Deviation:** `battery_plus` was dropped (its `upower`→`dbus` 0.7 conflicts with `wakelock_plus`'s `dbus` 0.8 in the shared workspace) in favour of a 20-line native call.

### Follow-up (2026-11-29): release workflow + crowd "nearby"
- `.github/workflows/release.yml`: tag `vX.Y.Z` → release APKs (upload key from secrets, else debug key) and unsigned IPAs, SHA256SUMS, provenance attestation. Manual run = dry run.
- Crowd home tab is now **附近**: Google Places (New) Nearby Search for gym / fitness_center / sports_complex within a 0.5–20 km slider, from the phone's GPS. Public/private split by name heuristic.
- Crowd number order: live count (Taipei sports centres) > crowd reports (proxy now accepts `place:<id>`, `GET /reports?ids=`) > hour-of-day model × estimated capacity. **Google Places has no Popular Times / live busyness field**, so private gyms show estimates.
- Sleep: dropped `healthkit.access` (clinical records), which blocked Personal Team signing.

## Open items needing the owner
- Google Cloud: enable Places API (New), create a key restricted to that API (+ iOS bundle `dev.itchysun.crowd`), paste it into crowd → 設定 or build with `--dart-define=GOOGLE_PLACES_KEY=…`. Nearby Search is billed per request (3 per refresh).
- Release signing: add `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` secrets for Play-uploadable APKs.
1. **Devices:** run the spike checklists B1/D1 on a real iPhone (Action Button) and an Android 14+ phone.
2. **Accounts/secrets:** TDX member keys, a Cloudflare KV namespace + `wrangler deploy`, a Home Assistant token, Apple signing (HealthKit capability on the App ID).
3. **Outreach:** the venue-data email in A1 (draft provided).
4. **Deferred:** the iOS Live Activity for capture (Widget Extension target), and migrating to `package:material_ui` when moving past Flutter 3.47.
