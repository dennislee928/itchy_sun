# intent_router

An offline, deterministic router that sorts a quick capture into reminder, todo, workout, idea, journal or inbox.
It handles zh-TW and English, Chinese numerals, due-time phrases (「明天下午三點半」, `in 2 hours`) and workout shapes (`深蹲 60 公斤 5 下`, `bench 135 lbs x 8`).

```dart
final r = IntentRouter().route('提醒我明天早上八點繳電話費');
// r.kind == IntentKind.reminder, r.due == tomorrow 08:00
```
