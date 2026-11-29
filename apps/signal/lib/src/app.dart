import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';

import 'ui/feed_page.dart';
import 'ui/review_page.dart';
import 'ui/settings_page.dart';
import 'ui/weak_page.dart';

class SignalApp extends StatelessWidget {
  const SignalApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '訊號',
    theme: buildTheme(AppSeeds.signal, Brightness.light),
    darkTheme: buildTheme(AppSeeds.signal, Brightness.dark),
    home: const HomeShell(),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  static const _pages = [FeedPage(), ReviewPage(), WeakPage(), SettingsPage()];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(index: _tab, children: _pages),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.radar), label: '訊號'),
        NavigationDestination(icon: Icon(Icons.school), label: '複習'),
        NavigationDestination(icon: Icon(Icons.psychology), label: '弱點'),
        NavigationDestination(icon: Icon(Icons.tune), label: '設定'),
      ],
    ),
  );
}
