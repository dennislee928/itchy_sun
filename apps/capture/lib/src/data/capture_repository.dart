import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:intent_router/intent_router.dart';
import 'package:uuid/uuid.dart';

import '../domain/capture_entry.dart';
import '../domain/workout_session.dart';

/// Persists captures, routes them, and schedules reminders.
class CaptureRepository {
  CaptureRepository({
    required this.store,
    required this.scheduler,
    IntentRouter? router,
    DateTime Function()? clock,
    this.quietHours = const QuietHours(23, 7),
  }) : _clock = clock ?? DateTime.now,
       router = router ?? IntentRouter(clock: clock);

  static const collection = 'captures';

  final DocumentStore store;
  final NoteScheduler scheduler;
  final IntentRouter router;
  final QuietHours quietHours;
  final DateTime Function() _clock;
  final _uuid = const Uuid();

  Future<CaptureEntry> captureText(
    String text, {
    required CaptureMode mode,
    CaptureSource source = CaptureSource.voice,
  }) async {
    final r = router.route(text);
    final entry = CaptureEntry(
      id: _uuid.v7(),
      createdAt: _clock(),
      mode: mode,
      source: source,
      text: r.text.isEmpty ? text.trim() : r.text,
      kind: r.kind,
      confidence: r.confidence,
      due: r.due,
      workout: r.workout == null
          ? null
          : {
              'exercise': r.workout!.exercise,
              'kg': r.workout!.weightKg,
              'reps': r.workout!.reps,
              'sets': r.workout!.sets,
            },
    );
    await _save(entry);
    await _scheduleIfNeeded(entry);
    return entry;
  }

  Future<CaptureEntry> saveWorkout(WorkoutSession s) async {
    final entry = CaptureEntry(
      id: _uuid.v7(),
      createdAt: _clock(),
      mode: CaptureMode.workout,
      source: CaptureSource.button,
      text: s.summary(),
      kind: IntentKind.workout,
      workout: s.toJson(),
    );
    await _save(entry);
    return entry;
  }

  Stream<List<CaptureEntry>> watchAll() => store
      .watch(collection)
      .map((docs) => [for (final d in docs) CaptureEntry.fromJson(d.data)]);

  Future<List<CaptureEntry>> all() async => [
    for (final d in await store.list(collection)) CaptureEntry.fromJson(d.data),
  ];

  Future<void> setDone(CaptureEntry e, bool done) async {
    await _save(e.copyWith(done: done));
    if (done) await scheduler.cancel(_noteKey(e));
  }

  /// User corrected the routing in review: treat as fully confident.
  Future<CaptureEntry> reclassify(CaptureEntry e, IntentKind kind) async {
    final updated = e.copyWith(kind: kind, confidence: 1);
    await _save(updated);
    await _scheduleIfNeeded(updated);
    return updated;
  }

  Future<void> delete(CaptureEntry e) async {
    await store.delete(collection, e.id);
    await scheduler.cancel(_noteKey(e));
  }

  Future<void> _save(CaptureEntry e) => store.put(collection, e.id, e.toJson());

  Future<void> _scheduleIfNeeded(CaptureEntry e) async {
    final due = e.due;
    if (due == null || e.done) return;
    if (e.kind != IntentKind.reminder && e.kind != IntentKind.todo) return;
    final planned = planNotes(
      [PlannedNote(key: _noteKey(e), at: due, title: e.text, payload: e.id)],
      now: _clock(),
      quiet: quietHours,
    );
    for (final n in planned) {
      await scheduler.schedule(n);
    }
  }

  static String _noteKey(CaptureEntry e) => 'capture:${e.id}';
}
