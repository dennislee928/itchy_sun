# Idea backlog (cleaned from the private reference)

The original table was duplicated, its column headers were missing and idea D had no scores.
The four criteria columns are kept as `C1–C4`, each scored 0–5, because their names are unknown.

| Rank | Idea | C1 | C2 | C3 | C4 | Total | Verdict | App |
|---|---|---|---|---|---|---|---|---|
| 1 | **B** 無螢幕語音／按鍵快記與意圖分流引擎 (screenless voice/button capture with intent routing: cycling, workout sets, bedtime brain-dump) | 5 | 4 | 4 (↓1, spike B1) | 4 | 17 | Highest overall score (pure software, no external data barriers, frequent use across scenarios) | `apps/capture` |
| 2 | **C** 高雜訊情報過濾與弱點排程系統 (high-noise intel filtering and weak-spot scheduling: security/OSS/market noise filter, spaced-repetition push for exam prep) | 5 | 4 | 5 | 3 | 17 | Highest personal ROI (data sources fully controllable) | `apps/signal` |
| 3 | **A** 公私場館混合人流與通勤決策器 (crowd levels at public and private venues plus commute decisions: TDX commute, public real-time counts, private-venue history, crowdsourcing) | 5 | 4 | 2 (↓2) | 5 | 16 (↓2) | High potential but a high operating barrier: cold start and venue partnerships | `apps/crowd` |
| 4 | **D** 多感測器睡眠備援與居家狀態聚合系統 (multi-sensor sleep backup and home-status aggregation: covers Garmin's missed nights, device battery status) | 4* | 4* | 3* | 4* | 15* (proposed, spike D1) | Feasible via HealthKit / Health Connect; Garmin stage coverage on Android unverified | `apps/sleep` |

## Verification notes (2026-11-29)

- **A**: TDX needs a member Client ID/Secret, with plan-based quotas since 2024-04-29 and a token limit of 20/min/IP, so it needs a server-side proxy.
  Real-time sports-center counts exist only as HTML on each center's site (e.g. `…/onsitenum`), and there is no open-data API.
- **B**: iOS `AudioRecordingIntent` reportedly cannot *start* a recording when the app is not already active, so this needs a device spike.
  `SpeechAnalyzer` (iOS 26) runs on-device but does not run in the Simulator.
- **C**: The NVD API key is tied to the requester and must not ship in a client. Reuse `vuln-sentinel` as the feed producer.
  FSRS has a maintained Dart package (`fsrs`).
- **D**: Garmin writes sleep, including stages, to Apple Health, and has written to Health Connect since about June 2025 with some fields withheld.

- **C (implemented)**: keyless sources confirmed: the CISA KEV JSON is public (~1.9 MB, includes CWEs) and GitHub `releases.atom` needs no token. vuln-sentinel's `reports/<date>.json` is consumed unchanged.

\* D's scores are proposed here; the original reference never scored D.

Spike results update this table: see `docs/spikes/`.
