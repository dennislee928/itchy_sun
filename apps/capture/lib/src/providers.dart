import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:native_bridge/native_bridge.dart';

import 'data/capture_repository.dart';
import 'domain/capture_entry.dart';
import 'domain/capture_flow.dart';
import 'services/feedback.dart';
import 'services/speech.dart';

// Platform services: overridden in main() and in tests.
final storeProvider = Provider<DocumentStore>(
  (ref) => throw UnimplementedError(),
);
final schedulerProvider = Provider<NoteScheduler>((ref) => MemoryScheduler());
final speechProvider = Provider<SpeechService>((ref) => DeviceSpeechService());
final feedbackProvider = Provider<FeedbackService>(
  (ref) => DeviceFeedbackService(),
);
final triggerSourceProvider = Provider<TriggerSource>(
  (ref) => FakeTriggerSource(),
);
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final repoProvider = Provider<CaptureRepository>(
  (ref) => CaptureRepository(
    store: ref.watch(storeProvider),
    scheduler: ref.watch(schedulerProvider),
    clock: ref.watch(clockProvider),
  ),
);

final flowProvider = Provider<CaptureFlow>(
  (ref) => CaptureFlow(
    speech: ref.watch(speechProvider),
    feedback: ref.watch(feedbackProvider),
    repo: ref.watch(repoProvider),
  ),
);

final entriesProvider = StreamProvider<List<CaptureEntry>>(
  (ref) => ref.watch(repoProvider).watchAll(),
);

final capsProvider = FutureProvider<PlatformCaps>(
  (ref) => ref.watch(triggerSourceProvider).capabilities('zh-TW'),
);
