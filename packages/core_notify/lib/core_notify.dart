/// Local notifications: a pure, testable planner plus a plugin-backed
/// [NoteScheduler]. Apps depend on the [NoteScheduler] interface so tests can use
/// [MemoryScheduler].
library;

export 'src/planner.dart';
export 'src/notifier.dart';
