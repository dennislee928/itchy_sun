# core_notify

`planNotes` is pure and covered by unit tests. It applies quiet hours, drops past notes and coalesces groups ("4 cards to review").
The `NoteScheduler` interface has two implementations: `LocalScheduler` (flutter_local_notifications, absolute UTC scheduling) and `MemoryScheduler` for tests.
