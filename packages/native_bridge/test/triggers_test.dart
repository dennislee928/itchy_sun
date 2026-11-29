import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_bridge/native_bridge.dart';
import 'package:native_bridge/src/messages.g.dart';

class _Host extends TriggerHostApi {
  String? pending = 'night';
  @override
  Future<String?> consumePendingTrigger() async {
    final p = pending;
    pending = null;
    return p;
  }

  @override
  Future<PlatformCaps> capabilities(String speechLocale) async => PlatformCaps(
    platform: 'test',
    osVersion: '1',
    appIntents: true,
    quickSettingsTile: false,
    onDeviceSpeech: speechLocale == 'zh-TW',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parse', () {
    expect(CaptureTrigger.parse('count'), CaptureTrigger.count);
    expect(CaptureTrigger.parse('bogus'), isNull);
    expect(CaptureTrigger.parse(null), isNull);
  });

  test('cold-start trigger then live triggers', () async {
    final src = PlatformTriggerSource(host: _Host());
    final got = <CaptureTrigger>[];
    final sub = src.triggers.listen(got.add);
    await pumpEventQueue();
    src.onTrigger('capture');
    src.onTrigger('nonsense');
    await pumpEventQueue();
    expect(got, [CaptureTrigger.night, CaptureTrigger.capture]);
    expect((await src.capabilities('zh-TW')).onDeviceSpeech, isTrue);
    await sub.cancel();
    src.dispose();
  });

  test('fake source', () async {
    final f = FakeTriggerSource();
    final first = f.triggers.first;
    f.fire(CaptureTrigger.count);
    expect(await first, CaptureTrigger.count);
    expect(ServicesBinding.instance, isNotNull);
  });
}
