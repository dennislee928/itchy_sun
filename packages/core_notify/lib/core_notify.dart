/// Local notifications: a pure, testable planner plus a plugin-backed
/// [Notifier]. Apps depend on the [Notifier] interface so tests can use
/// [MemoryNotifier].
library;

export 'src/planner.dart';
export 'src/notifier.dart';
