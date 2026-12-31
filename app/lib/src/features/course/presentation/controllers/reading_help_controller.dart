import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/course/data/reading_help_store.dart';

/// Whether the cards of the course show how their texts are read in Latin letters ("reading
/// help"), for a learner who cannot read the script yet.
///
/// Until the learner chooses, it shows at A1 and not after: by A2 the script is known. Their
/// choice ([set]) then holds at every level and is remembered on the device.
class ReadingHelpController extends ChangeNotifier {
  ReadingHelpController({ReadingHelpStore store = const ReadingHelpStore()}) : _store = store;

  /// The app's one controller: every card listens to it.
  static ReadingHelpController instance = ReadingHelpController();

  final ReadingHelpStore _store;
  bool? _choice;
  bool _loaded = false;
  Future<void> _writing = Future<void>.value();

  /// The learner's own choice; null while they made none.
  bool? get choice => _choice;

  /// Whether a card of level [cefr] shows its readings.
  bool showsFor(String cefr) => _choice ?? cefr.trim().toUpperCase().startsWith('A1');

  /// Reads the remembered choice, once.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final stored = await _store.read();
      if (stored != null && _choice == null) {
        _choice = stored;
        notifyListeners();
      }
    } catch (_) {
      // Without storage the level decides.
    }
  }

  void set(bool on) {
    if (_choice == on) return;
    _choice = on;
    notifyListeners();
    // One write after the other, so the last choice is the one kept.
    _writing = _writing.then((_) => _store.write(on)).catchError((Object _) {});
    unawaited(_writing);
  }
}
