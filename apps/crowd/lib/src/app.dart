import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';

import 'ui/nearby_page.dart';
import 'ui/pages.dart';

class CrowdApp extends StatelessWidget {
  const CrowdApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '人流通勤',
    theme: buildTheme(AppSeeds.crowd, Brightness.light),
    darkTheme: buildTheme(AppSeeds.crowd, Brightness.dark),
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
      children: [
        NearbyPage(onOpenSettings: () => setState(() => _i = 3)),
        const TripsPage(),
        const VenuesPage(),
        const SettingsPage(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _i,
      onDestinationSelected: (i) => setState(() => _i = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.near_me), label: '附近'),
        NavigationDestination(icon: Icon(Icons.route), label: '行程'),
        NavigationDestination(icon: Icon(Icons.groups), label: '場館'),
        NavigationDestination(icon: Icon(Icons.tune), label: '設定'),
      ],
    ),
  );
}
