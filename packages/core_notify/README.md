# core_notify

`planNotes` is pure and covered by unit tests. It applies quiet hours, drops past notes and coalesces groups ("4 cards to review").
The `Notifier` interface has two implementations: `LocalNotifier` (flutter_local_notifications, absolute UTC scheduling) and `MemoryNotifier` for tests.
