import 'dart:async';

import 'package:archipelago/src/features/dictionary/data/flashcard_export_service.dart';
import 'package:archipelago/src/features/dictionary/domain/flashcard_export.dart';
import 'package:flutter/foundation.dart';

/// The user's flashcard exports (Settings → Exports, the export drawer, export pushes).
///
/// Exports are printed on the server; while one is queued or running and someone listens,
/// the list is polled so its progress moves. The push when it is ready is the signal when
/// nobody is looking (or the app was closed).
class FlashcardExportsController extends ChangeNotifier {
  FlashcardExportsController._();

  static final FlashcardExportsController instance = FlashcardExportsController._();

  static const _pollEvery = Duration(seconds: 4);

  List<FlashcardExport> _items = const [];
  int _maxCards = FlashcardExportList.defaultMaxCards;
  int _retentionDays = 7;
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  final Set<String> _opening = {};
  Timer? _poll;

  List<FlashcardExport> get items => _items;
  int get maxCards => _maxCards;
  int get retentionDays => _retentionDays;
  bool get loading => _loading;
  bool get loaded => _loaded;
  String? get error => _error;
  bool get hasActive => _items.any((e) => e.isActive);
  bool isOpening(String id) => _opening.contains(id);

  FlashcardExport? byId(String id) {
    for (final e in _items) {
      if (e.id == id) return e;
    }
    return null;
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _schedulePoll();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _stopPoll();
  }

  void _schedulePoll() {
    if (!hasActive || !hasListeners) {
      _stopPoll();
      return;
    }
    _poll ??= Timer.periodic(_pollEvery, (_) => refresh(quiet: true));
  }

  void _stopPoll() {
    _poll?.cancel();
    _poll = null;
  }

  /// Load the list; [quiet] keeps the current one on screen (polling, pull to refresh).
  Future<void> refresh({bool quiet = false}) async {
    if (_loading) return;
    _loading = true;
    if (!quiet) {
      _error = null;
      notifyListeners();
    }
    try {
      final list = await FlashcardExportService.list();
      _items = list.items;
      _maxCards = list.maxCards;
      _retentionDays = list.retentionDays;
      _loaded = true;
      // The copy on this device follows the server: gone once the export expires or is deleted.
      unawaited(FlashcardExportService.clearDownloads(keep: {
        for (final e in _items)
          if (e.status == FlashcardExportStatus.ready) e.id,
      }));
      _error = null;
    } on FlashcardExportFailure catch (e) {
      if (!quiet) _error = e.message;
    } finally {
      _loading = false;
      notifyListeners();
      _schedulePoll();
    }
  }

  /// Queue an export; it shows at the top of the list right away. Throws [FlashcardExportFailure].
  Future<FlashcardExport> start({
    required List<int> conceptIds,
    required String languageFront,
    required String languageBack,
    bool arrangeForA4 = false,
    bool includeTitleCard = false,
    bool landscape = false,
    List<String>? learningScriptCodes,
    int? topicId,
  }) async {
    final export = await FlashcardExportService.create(
      conceptIds: conceptIds,
      languageFront: languageFront,
      languageBack: languageBack,
      arrangeForA4: arrangeForA4,
      includeTitleCard: includeTitleCard,
      landscape: landscape,
      learningScriptCodes: learningScriptCodes,
      topicId: topicId,
    );
    _put(export);
    return export;
  }

  /// Make an expired or failed export again. Throws [FlashcardExportFailure].
  Future<FlashcardExport> again(String id) async {
    final export = await FlashcardExportService.again(id);
    _put(export);
    return export;
  }

  /// Remove from the history (stops it if it still runs). Throws [FlashcardExportFailure].
  Future<void> remove(String id) async {
    await FlashcardExportService.delete(id);
    _items = [for (final e in _items) if (e.id != id) e];
    notifyListeners();
    _schedulePoll();
  }

  /// Download (first time) and share the PDF. Throws [FlashcardExportFailure].
  Future<void> open(FlashcardExport export) async {
    if (!_opening.add(export.id)) return;
    notifyListeners();
    try {
      await FlashcardExportService.open(export);
    } finally {
      _opening.remove(export.id);
      notifyListeners();
    }
  }

  /// A push about [id] arrived or was tapped: bring the list up to date and return it.
  Future<FlashcardExport?> refreshFor(String id) async {
    try {
      final fresh = await FlashcardExportService.get(id);
      _put(fresh);
      return fresh;
    } on FlashcardExportFailure {
      return byId(id);
    }
  }

  /// Signed out: nothing of the previous user's stays.
  void clear() {
    unawaited(FlashcardExportService.clearDownloads());
    _items = const [];
    _loaded = false;
    _error = null;
    _stopPoll();
    notifyListeners();
  }

  /// Tests: show [items] as if loaded from the server.
  @visibleForTesting
  void debugSetItems(List<FlashcardExport> items, {int retentionDays = 7}) {
    _items = items;
    _retentionDays = retentionDays;
    _loaded = true;
    _error = null;
    notifyListeners();
  }

  void _put(FlashcardExport export) {
    final rest = [for (final e in _items) if (e.id != export.id) e];
    final existed = rest.length != _items.length;
    _items = existed
        ? [for (final e in _items) e.id == export.id ? export : e]
        : [export, ...rest];
    notifyListeners();
    _schedulePoll();
  }
}
