import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

/// A stored JSON document.
class Doc {
  const Doc({
    required this.collection,
    required this.id,
    required this.data,
    required this.updatedAt,
  });

  final String collection;
  final String id;
  final Map<String, Object?> data;
  final DateTime updatedAt;
}

class _DocDb extends GeneratedDatabase {
  _DocDb(super.executor);

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement('''
        CREATE TABLE docs (
          collection TEXT NOT NULL,
          id TEXT NOT NULL,
          data TEXT NOT NULL,
          updated_at INTEGER NOT NULL,
          PRIMARY KEY (collection, id)
        )''');
      await customStatement(
        'CREATE INDEX docs_by_time ON docs (collection, updated_at)',
      );
    },
  );
}

/// Collection/id keyed JSON store with change streams.
class DocumentStore {
  DocumentStore(QueryExecutor executor, {DateTime Function()? clock})
    : _db = _DocDb(executor),
      _clock = clock ?? DateTime.now;

  final _DocDb _db;
  final DateTime Function() _clock;
  final _changes = StreamController<String>.broadcast();

  Future<void> put(String collection, String id, Map<String, Object?> data) =>
      putAll(collection, {id: data});

  Future<void> putAll(
    String collection,
    Map<String, Map<String, Object?>> docs,
  ) async {
    if (docs.isEmpty) return;
    final ts = _clock().millisecondsSinceEpoch;
    await _db.transaction(() async {
      for (final e in docs.entries) {
        await _db.customInsert(
          'INSERT INTO docs (collection, id, data, updated_at) '
          'VALUES (?, ?, ?, ?) '
          'ON CONFLICT(collection, id) DO UPDATE SET '
          'data = excluded.data, updated_at = excluded.updated_at',
          variables: [
            Variable.withString(collection),
            Variable.withString(e.key),
            Variable.withString(jsonEncode(e.value)),
            Variable.withInt(ts),
          ],
        );
      }
    });
    _changes.add(collection);
  }

  Future<Doc?> get(String collection, String id) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM docs WHERE collection = ? AND id = ?',
          variables: [Variable.withString(collection), Variable.withString(id)],
        )
        .get();
    return rows.isEmpty ? null : _toDoc(rows.single);
  }

  /// Documents in [collection], newest first.
  Future<List<Doc>> list(String collection, {int? limit}) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM docs WHERE collection = ? '
          'ORDER BY updated_at DESC, id ${limit == null ? '' : 'LIMIT $limit'}',
          variables: [Variable.withString(collection)],
        )
        .get();
    return rows.map(_toDoc).toList();
  }

  Future<bool> delete(String collection, String id) async {
    final n = await _db.customUpdate(
      'DELETE FROM docs WHERE collection = ? AND id = ?',
      variables: [Variable.withString(collection), Variable.withString(id)],
      updateKind: UpdateKind.delete,
    );
    if (n > 0) _changes.add(collection);
    return n > 0;
  }

  /// Emits the current list, then again after every change to [collection].
  Stream<List<Doc>> watch(String collection) {
    late StreamController<List<Doc>> out;
    StreamSubscription<String>? sub;
    Future<void> emit() async {
      final docs = await list(collection);
      if (!out.isClosed) out.add(docs);
    }

    out = StreamController<List<Doc>>(
      onListen: () {
        // Subscribe before the first read so no change is missed.
        sub = _changes.stream
            .where((c) => c == collection)
            .listen((_) => emit());
        emit();
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  /// Every document, for backup/export: `{collection: {id: data}}`.
  Future<Map<String, Map<String, Object?>>> exportAll() async {
    final rows = await _db
        .customSelect('SELECT * FROM docs ORDER BY collection, id')
        .get();
    final out = <String, Map<String, Object?>>{};
    for (final r in rows) {
      final d = _toDoc(r);
      (out[d.collection] ??= {})[d.id] = d.data;
    }
    return out;
  }

  Future<void> importAll(Map<String, Map<String, Object?>> dump) async {
    for (final c in dump.entries) {
      await putAll(c.key, {
        for (final d in c.value.entries)
          d.key: Map<String, Object?>.from(d.value! as Map),
      });
    }
  }

  Future<void> close() async {
    await _changes.close();
    await _db.close();
  }

  Doc _toDoc(QueryRow r) => Doc(
    collection: r.read<String>('collection'),
    id: r.read<String>('id'),
    data: Map<String, Object?>.from(jsonDecode(r.read<String>('data')) as Map),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(r.read<int>('updated_at')),
  );
}
