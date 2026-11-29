import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'planner.dart';

abstract interface class NoteScheduler {
  Future<bool> init();
  Future<void> schedule(PlannedNote note);
  Future<void> cancel(String key);
  Future<void> cancelAll();

  /// Shows immediately (e.g. capture confirmation when the screen is off).
  Future<void> showNow(PlannedNote note);
}

/// In-memory notifier for tests and previews.
class MemoryScheduler implements NoteScheduler {
  final scheduled = <String, PlannedNote>{};
  final shown = <PlannedNote>[];

  @override
  Future<bool> init() async => true;
  @override
  Future<void> schedule(PlannedNote note) async => scheduled[note.key] = note;
  @override
  Future<void> cancel(String key) async => scheduled.remove(key);
  @override
  Future<void> cancelAll() async => scheduled.clear();
  @override
  Future<void> showNow(PlannedNote note) async => shown.add(note);
}

/// `flutter_local_notifications`-backed implementation.
///
/// One-off notes are scheduled as absolute UTC instants, so no device time
/// zone lookup is needed.
class LocalScheduler implements NoteScheduler {
  LocalScheduler({
    this.channelId = 'itch_default',
    this.channelName = 'Reminders',
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final String channelId;
  final String channelName;
  final FlutterLocalNotificationsPlugin _plugin;

  NotificationDetails get _details => NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      channelName,
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: const DarwinNotificationDetails(),
  );

  @override
  Future<bool> init() async {
    tzdata.initializeTimeZones();
    final ok = await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
    );
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    }
    return ok ?? false;
  }

  @override
  Future<void> schedule(PlannedNote note) => _plugin.zonedSchedule(
    id: note.id,
    scheduledDate: tz.TZDateTime.from(note.at.toUtc(), tz.UTC),
    notificationDetails: _details,
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    title: note.title,
    body: note.body,
    payload: note.payload,
  );

  @override
  Future<void> showNow(PlannedNote note) => _plugin.show(
    id: note.id,
    title: note.title,
    body: note.body,
    notificationDetails: _details,
    payload: note.payload,
  );

  @override
  Future<void> cancel(String key) =>
      _plugin.cancel(id: stableNotificationId(key));

  @override
  Future<void> cancelAll() => _plugin.cancelAll();
}
