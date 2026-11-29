import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../domain/capture_entry.dart';
import '../domain/confirmation.dart';
import '../providers.dart';
import 'remote_keys.dart';

/// Full-screen black pad. Tap (or remote button) = speak one capture.
/// Long press = leave. [autoStart] begins listening immediately (used when
/// launched from the Action Button / QS tile).
class CapturePage extends ConsumerStatefulWidget {
  const CapturePage({super.key, required this.mode, this.autoStart = false});
  final CaptureMode mode;
  final bool autoStart;

  @override
  ConsumerState<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends ConsumerState<CapturePage> {
  String _status = '';
  int _count = 0;

  @override
  void initState() {
    super.initState();
    // Ride mode keeps the screen on (phone in a mount); night lets it sleep.
    if (widget.mode == CaptureMode.ride) WakelockPlus.enable();
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
    }
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _capture() async {
    final flow = ref.read(flowProvider);
    if (flow.busy) return;
    setState(() => _status = '聆聽中…');
    final e = await flow.captureOnce(
      widget.mode,
      onPartial: (p) => mounted ? setState(() => _status = p) : null,
    );
    if (!mounted) return;
    setState(() {
      if (e == null) {
        _status = '沒聽到';
      } else {
        _count++;
        _status = '${kindLabel(e.kind)}：${e.text}';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final night = widget.mode == CaptureMode.night;
    return Theme(
      data: buildNightTheme(),
      child: Scaffold(
        body: RemoteKeyListener(
          onPress: _capture,
          onLongPress: () => context.go('/'),
          child: Stack(
            children: [
              BlackoutPad(
                onTap: _capture,
                onLongPress: () => context.go('/'),
                hint: night ? null : '點一下說話 · 長按離開',
                semanticsLabel: night ? '睡前卸載' : '騎車快記',
              ),
              if (!night || _status.isNotEmpty)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 48,
                  child: IgnorePointer(
                    child: Text(
                      '$_status${_count > 0 ? '  ($_count)' : ''}',
                      key: const Key('capture-status'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: night
                            ? const Color(0xFF2A0606)
                            : const Color(0xFF6E1414),
                        fontSize: night ? 12 : 18,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
