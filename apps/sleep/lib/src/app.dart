import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';

import 'ui/pages.dart';

class SleepApp extends StatelessWidget {
  const SleepApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '睡眠備援',
    theme: buildTheme(AppSeeds.sleep, Brightness.light),
    darkTheme: buildTheme(AppSeeds.sleep, Brightness.dark),
    // Evening use: follow the system (dark at night if configured).
    themeMode: ThemeMode.system,
    home: const _Shell(),
  );
}

class _Shell extends StatefulWidget {
  const _Shell();
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _i = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _i,
      children: const [NightsPage(), DevicesPage(), SettingsPage()],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _i,
      onDestinationSelected: (i) => setState(() => _i = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.bedtime), label: '睡眠'),
        NavigationDestination(icon: Icon(Icons.battery_std), label: '電量'),
        NavigationDestination(icon: Icon(Icons.tune), label: '設定'),
      ],
    ),
  );
}
