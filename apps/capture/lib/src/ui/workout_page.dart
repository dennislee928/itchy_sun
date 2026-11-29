import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intent_router/intent_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../domain/workout_session.dart';
import '../providers.dart';
import 'remote_keys.dart';

/// Tap = +1 set (copies last weight/reps). Long press = next exercise.
/// Double tap = voice detail ("深蹲 60 公斤 5 下").
class WorkoutPage extends ConsumerStatefulWidget {
  const WorkoutPage({super.key, this.tapOnOpen = false});

  /// Launched from a "count" trigger: log a set immediately.
  final bool tapOnOpen;

  @override
  ConsumerState<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends ConsumerState<WorkoutPage> {
  late final WorkoutSession _s = WorkoutSession(
    startedAt: ref.read(clockProvider)(),
  );
  final _router = IntentRouter();

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    if (widget.tapOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tap());
    }
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _tap() async {
    final n = _s.tapSet(ref.read(clockProvider)());
    setState(() {});
    final fb = ref.read(feedbackProvider);
    await fb.tick();
    await fb.say('第$n組');
  }

  Future<void> _next() async {
    _s.nextExercise();
    setState(() {});
    await ref.read(feedbackProvider).say('下一個動作');
  }

  Future<void> _voice() async {
    final text = await ref.read(speechProvider).listenOnce(localeId: 'zh-TW');
    if (text == null) return;
    final w = _router.route(text).workout ?? WorkoutEntry(exercise: text);
    _s.applyVoice(w, ref.read(clockProvider)());
    setState(() {});
    await ref.read(feedbackProvider).say(_s.current.name ?? '已更新');
  }

  Future<void> _finish() async {
    if (_s.totalSets > 0) await ref.read(repoProvider).saveWorkout(_s);
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final cur = _s.current;
    final last = cur.sets.lastOrNull;
    return Theme(
      data: buildNightTheme(),
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: Text(_s.summary(), key: const Key('workout-summary')),
          actions: [
            IconButton(
              tooltip: '復原',
              icon: const Icon(Icons.undo),
              onPressed: () => setState(_s.undo),
            ),
            TextButton(onPressed: _finish, child: const Text('完成')),
          ],
        ),
        body: RemoteKeyListener(
          onPress: _tap,
          onLongPress: _next,
          child: BlackoutPad(
            onTap: _tap,
            onLongPress: _next,
            onDoubleTap: _voice,
            hint:
                '${cur.name ?? '動作${_s.exercises.length}'} · 第 ${cur.sets.length} 組'
                '${last?.weightKg != null ? ' · ${last!.weightKg}kg' : ''}'
                '${last?.reps != null ? ' × ${last!.reps}' : ''}\n\n'
                '點一下 +1 組 · 長按 下一個動作 · 點兩下 語音補充',
          ),
        ),
      ),
    );
  }
}
