import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('BlackoutPad dispatches tap and long-press', (tester) async {
    var taps = 0, longs = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildNightTheme(),
        home: BlackoutPad(
          onTap: () => taps++,
          onLongPress: () => longs++,
          hint: 'tap',
        ),
      ),
    );
    await tester.tap(find.byType(BlackoutPad));
    await tester.longPress(find.byType(BlackoutPad));
    expect(taps, 1);
    expect(longs, 1);
  });

  testWidgets('EmptyState and MetricTile render', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppSeeds.signal, Brightness.light),
        home: const Scaffold(
          body: Column(
            children: [
              MetricTile(label: 'Gym', value: '37 / 80', caption: 'quiet'),
              Expanded(
                child: EmptyState(icon: Icons.inbox, message: 'Nothing yet'),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('37 / 80'), findsOneWidget);
    expect(find.text('Nothing yet'), findsOneWidget);
  });

  test('night theme has no blue-dominant colours', () {
    final s = buildNightTheme().colorScheme;
    for (final c in [s.primary, s.onSurface, s.surface]) {
      expect((c.b * 255).round() <= (c.r * 255).round(), isTrue);
    }
  });
}
