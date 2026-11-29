import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:srs/srs.dart';

import 'data/signal_repository.dart';
import 'data/sources.dart';
import 'data/study_repository.dart';
import 'domain/scoring.dart';
import 'domain/signal_item.dart';

final storeProvider = Provider<DocumentStore>(
  (ref) => throw UnimplementedError(),
);
final schedulerProvider = Provider<NoteScheduler>((ref) => MemoryScheduler());
final tokenStoreProvider = Provider<TokenStore>((ref) => MemoryTokenStore());
final httpProvider = Provider<http.Client>((ref) => http.Client());
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final signalRepoProvider = Provider<SignalRepository>(
  (ref) => SignalRepository(
    store: ref.watch(storeProvider),
    fetcher: SourceFetcher(ref.watch(httpProvider)),
    tokens: ref.watch(tokenStoreProvider),
    clock: ref.watch(clockProvider),
  ),
);

final engineProvider = Provider<SrsEngine>(
  (ref) => SrsEngine(clock: ref.watch(clockProvider)),
);

final studyRepoProvider = Provider<StudyRepository>(
  (ref) => StudyRepository(
    store: ref.watch(storeProvider),
    engine: ref.watch(engineProvider),
    scheduler: ref.watch(schedulerProvider),
  ),
);

final itemsProvider = StreamProvider<List<SignalItem>>(
  (ref) => ref.watch(signalRepoProvider).watchItems(),
);
final seenProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(signalRepoProvider).watchSeen(),
);
final cardsProvider = StreamProvider<List<StudyItem>>(
  (ref) => ref.watch(studyRepoProvider).watch(),
);
final watchlistProvider = FutureProvider<Watchlist>(
  (ref) => ref.watch(signalRepoProvider).watchlist(),
);
final sourcesProvider = FutureProvider<List<SourceConfig>>(
  (ref) => ref.watch(signalRepoProvider).sources(),
);

final showNoiseProvider = NotifierProvider<ShowNoise, bool>(ShowNoise.new);

class ShowNoise extends Notifier<bool> {
  @override
  bool build() => false;
  void toggle() => state = !state;
}

final rankedProvider = Provider<List<Scored>>((ref) {
  final items = ref.watch(itemsProvider).value ?? const [];
  final w = ref.watch(watchlistProvider).value ?? const Watchlist();
  final seen = ref.watch(seenProvider).value ?? const <String>{};
  return rank(
    items,
    w,
    ref.watch(clockProvider)().toUtc(),
    seen: seen,
    includeNoise: ref.watch(showNoiseProvider),
  );
});
