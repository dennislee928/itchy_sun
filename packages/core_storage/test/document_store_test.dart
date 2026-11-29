import 'package:core_storage/core_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DocumentStore store;
  var t = DateTime(2026, 11, 29, 8);

  setUp(() {
    t = DateTime(2026, 11, 29, 8);
    store = DocumentStore(NativeDatabase.memory(), clock: () => t);
  });
  tearDown(() => store.close());

  test('put/get/upsert/delete', () async {
    await store.put('notes', 'a', {'text': 'hi', 'n': 1});
    expect((await store.get('notes', 'a'))!.data, {'text': 'hi', 'n': 1});
    await store.put('notes', 'a', {'text': 'hello'});
    expect((await store.get('notes', 'a'))!.data['text'], 'hello');
    expect(await store.delete('notes', 'a'), isTrue);
    expect(await store.get('notes', 'a'), isNull);
    expect(await store.delete('notes', 'a'), isFalse);
  });

  test('list is newest first and scoped to collection', () async {
    await store.put('notes', 'old', {'v': 1});
    t = t.add(const Duration(minutes: 1));
    await store.put('notes', 'new', {'v': 2});
    await store.put('other', 'x', {'v': 3});
    final ids = (await store.list('notes')).map((d) => d.id);
    expect(ids, ['new', 'old']);
    expect(await store.list('notes', limit: 1), hasLength(1));
  });

  test('watch emits on changes to its collection', () async {
    final seen = <int>[];
    final sub = store.watch('notes').listen((l) => seen.add(l.length));
    await pumpEventQueue();
    await store.put('notes', 'a', {});
    await store.put('other', 'z', {});
    await store.put('notes', 'b', {});
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, [0, 1, 2]);
  });

  test('export/import round-trip', () async {
    await store.putAll('c', {
      '1': {'a': 1},
      '2': {
        'b': [1, 2],
      },
    });
    final dump = await store.exportAll();
    final other = DocumentStore(NativeDatabase.memory());
    await other.importAll(dump);
    expect(await other.exportAll(), dump);
    await other.close();
  });
}
