# itchy_sun · four local-first mobile apps

A Flutter monorepo (Dart pub workspace + melos).

| App | Idea | Status |
|---|---|---|
| `apps/capture` | B: screenless voice/button capture with intent routing | Phase 1 |
| `apps/signal` | C: noise filtering and FSRS weak-spot review | Phase 2 |
| `apps/crowd` | A: venue crowd levels and commute decisions | Phase 3 |
| `apps/sleep` | D: sleep backup and home/device status | Phase 4 |

See `docs/plan.md` for the plan and `docs/ideas.md` for the cleaned idea table and verification notes.

```bash
dart pub global activate melos
dart pub get
melos run analyze
melos run test
```
