import 'package:core_storage/core_storage.dart';

import '../domain/scoring.dart';
import '../domain/signal_item.dart';
import 'sources.dart';

class RefreshReport {
  const RefreshReport({
    required this.fetched,
    required this.total,
    required this.errors,
  });
  final int fetched;
  final int total;
  final List<String> errors;
}

/// Items, watchlist, sources and seen-state, persisted locally.
class SignalRepository {
  SignalRepository({
    required this.store,
    required this.fetcher,
    required this.tokens,
    DateTime Function()? clock,
    this.retention = const Duration(days: 45),
  }) : _clock = clock ?? DateTime.now;

  static const items = 'items';
  static const settings = 'settings';
  static const seenCol = 'seen';

  final DocumentStore store;
  final SourceFetcher fetcher;
  final TokenStore tokens;
  final Duration retention;
  final DateTime Function() _clock;

  Future<Watchlist> watchlist() async {
    final d = await store.get(settings, 'watchlist');
    return d == null ? const Watchlist() : Watchlist.fromJson(d.data);
  }

  Future<void> saveWatchlist(Watchlist w) =>
      store.put(settings, 'watchlist', w.toJson());

  Future<List<SourceConfig>> sources() async {
    final d = await store.get(settings, 'sources');
    if (d == null) return defaultSources;
    return [
      for (final s in (d.data['list']! as List).cast<Map<String, Object?>>())
        SourceConfig.fromJson(s),
    ];
  }

  Future<void> saveSources(List<SourceConfig> list) =>
      store.put(settings, 'sources', {
        'list': [for (final s in list) s.toJson()],
      });

  Future<List<SignalItem>> all() async => [
    for (final d in await store.list(items)) SignalItem.fromJson(d.data),
  ];

  Stream<List<SignalItem>> watchItems() => store
      .watch(items)
      .map((docs) => [for (final d in docs) SignalItem.fromJson(d.data)]);

  Future<Set<String>> seen() async => {
    for (final d in await store.list(seenCol)) d.id,
  };

  Stream<Set<String>> watchSeen() =>
      store.watch(seenCol).map((d) => {for (final x in d) x.id});

  Future<void> markSeen(String id) => store.put(seenCol, id, const {});

  /// Fetches every enabled source (failures are reported, not fatal),
  /// merges with stored items and prunes old ones.
  Future<RefreshReport> refresh() async {
    final now = _clock().toUtc();
    final errors = <String>[];
    final fresh = <SignalItem>[];
    final enabled = (await sources()).where((s) => s.enabled).toList();
    final results = await Future.wait([
      for (final s in enabled)
        () async {
          try {
            return await fetcher.fetch(
              s,
              now: now,
              token: s.needsToken ? await tokens.read(s.id) : null,
            );
          } on Object catch (e) {
            errors.add(e is SourceError ? e.toString() : '${s.label}: $e');
            return const <SignalItem>[];
          }
        }(),
    ]);
    for (final r in results) {
      fresh.addAll(r);
    }

    final existing = await all();
    final cutoff = now.subtract(retention);
    final merged = dedupe([...existing, ...fresh])
        .where((i) => i.published == null || i.published!.isAfter(cutoff))
        .toList();

    // Replace the collection: merging may change canonical ids.
    final keep = {for (final m in merged) m.id};
    for (final e in existing) {
      if (!keep.contains(e.id)) await store.delete(items, e.id);
    }
    await store.putAll(items, {for (final m in merged) m.id: m.toJson()});
    return RefreshReport(
      fetched: fresh.length,
      total: merged.length,
      errors: errors,
    );
  }
}
