/// Rule-based router that turns a short spoken/typed capture into an intent.
///
/// Deliberately deterministic and offline: it runs on transcripts produced
/// on-device, so no text leaves the phone. An optional LLM step can be layered
/// on top later for [IntentKind.inbox] items.
library;

export 'src/intent.dart';
export 'src/router.dart';
export 'src/time_parser.dart' show parseDue;
export 'src/numerals.dart' show parseZhNumber;
