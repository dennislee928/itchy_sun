import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Maps keys from Bluetooth shutter remotes / headset buttons / keyboards to
/// press and long-press. Most cheap BT remotes send Volume Up or Enter.
class RemoteKeyListener extends StatefulWidget {
  const RemoteKeyListener({
    super.key,
    required this.child,
    required this.onPress,
    this.onLongPress,
    this.longPress = const Duration(milliseconds: 600),
  });

  final Widget child;
  final VoidCallback onPress;
  final VoidCallback? onLongPress;
  final Duration longPress;

  static final keys = {
    LogicalKeyboardKey.audioVolumeUp,
    LogicalKeyboardKey.audioVolumeDown,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.mediaPlayPause,
    LogicalKeyboardKey.mediaPlay,
    LogicalKeyboardKey.mediaTrackNext,
    LogicalKeyboardKey.camera,
  };

  @override
  State<RemoteKeyListener> createState() => _RemoteKeyListenerState();
}

class _RemoteKeyListenerState extends State<RemoteKeyListener> {
  final _downAt = <LogicalKeyboardKey, Duration>{};
  final _longFired = <LogicalKeyboardKey>{};

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
    if (!RemoteKeyListener.keys.contains(k)) return KeyEventResult.ignored;
    if (e is KeyDownEvent) {
      _downAt[k] = e.timeStamp;
      _longFired.remove(k);
    } else if (e is KeyRepeatEvent) {
      final start = _downAt[k];
      if (start != null &&
          !_longFired.contains(k) &&
          e.timeStamp - start >= widget.longPress &&
          widget.onLongPress != null) {
        _longFired.add(k);
        widget.onLongPress!();
      }
    } else if (e is KeyUpEvent) {
      final start = _downAt.remove(k);
      if (_longFired.remove(k)) return KeyEventResult.handled;
      final held = start == null ? Duration.zero : e.timeStamp - start;
      if (held >= widget.longPress && widget.onLongPress != null) {
        widget.onLongPress!();
      } else {
        widget.onPress();
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) =>
      Focus(autofocus: true, onKeyEvent: _onKey, child: widget.child);
}
