import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/sheets/visibility_options_sheet.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/shared/presentation/card_learn_filter_sync.dart';

/// Holds references for the Cards/Learn shared filter flow (app bar + top sheet).
class CardLearnFilterHost extends ChangeNotifier {
  CardLearnFilterHost();

  final GlobalKey filterButtonIconKey =
      GlobalKey(debugLabel: 'cardLearnFilterAppBar');

  LearnController? _learn;
  DictionaryController? _dictionary;
  GlobalKey<VisibilityOptionsContentState>? _dictionaryVisibilityContentKey;
  Future<void> Function()? _afterLearnSharedFilterApply;
  void Function(String query)? _learnFilterSheetSearchChanged;
  void Function(List<Map<String, dynamic>> rows)? _learnScriptOptionsLoaded;
  int Function()? _currentTabIndex;
  List<Map<String, dynamic>> _learnScriptFilterOptions = [];

  LearnController? get learn => _learn;
  DictionaryController? get dictionary => _dictionary;
  GlobalKey<VisibilityOptionsContentState>? get dictionaryVisibilityContentKey =>
      _dictionaryVisibilityContentKey;

  void setCurrentTabIndexProvider(int Function() provider) {
    _currentTabIndex = provider;
  }

  /// Updates cached script rows for the shell filter sheet only (no [LearnScreen] callback).
  void cacheLearnScriptFilterOptionsOnly(List<Map<String, dynamic>> rows) {
    _learnScriptFilterOptions = List<Map<String, dynamic>>.from(rows);
  }

  /// Script rows loaded inside the filter sheet trailing; updates cache and notifies [LearnScreen].
  void applyLearnScriptOptionsFromTrailing(List<Map<String, dynamic>> rows) {
    _learnScriptFilterOptions = List<Map<String, dynamic>>.from(rows);
    _learnScriptOptionsLoaded?.call(rows);
  }

  List<Map<String, dynamic>> get learnScriptFilterOptions =>
      List<Map<String, dynamic>>.from(_learnScriptFilterOptions);

  int get currentShellTabIndex => _currentTabIndex?.call() ?? 0;

  void bindLearn(
    LearnController controller, {
    Future<void> Function()? afterSharedFilterApply,
    void Function(String query)? learnFilterSheetSearchChanged,
    void Function(List<Map<String, dynamic>> rows)? onLearnScriptOptionsLoaded,
  }) {
    _learn = controller;
    _afterLearnSharedFilterApply = afterSharedFilterApply;
    _learnFilterSheetSearchChanged = learnFilterSheetSearchChanged;
    _learnScriptOptionsLoaded = onLearnScriptOptionsLoaded;
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      syncDictionaryFromLearnIfPossible();
    });
  }

  void unbindLearn() {
    _learn = null;
    _afterLearnSharedFilterApply = null;
    _learnFilterSheetSearchChanged = null;
    _learnScriptOptionsLoaded = null;
    notifyListeners();
  }

  void bindDictionary(
    DictionaryController? controller, {
    GlobalKey<VisibilityOptionsContentState>? visibilityContentKey,
  }) {
    _dictionary = controller;
    if (controller == null) {
      _dictionaryVisibilityContentKey = null;
    } else {
      _dictionaryVisibilityContentKey = visibilityContentKey;
    }
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      syncDictionaryFromLearnIfPossible();
    });
  }

  Future<void> runAfterLearnSharedFilterApply() async {
    final fn = _afterLearnSharedFilterApply;
    if (fn != null) await fn();
  }

  void learnSearchFromFilterSheet(String query) {
    _learnFilterSheetSearchChanged?.call(query);
  }

  /// Copies concept filter fields from Learn to Dictionary when both are bound.
  void syncDictionaryFromLearnIfPossible() {
    final l = _learn;
    final d = _dictionary;
    if (l == null || d == null) return;
    mirrorLearnFiltersToDictionary(l, d);
  }

  /// Copies concept filter fields from Dictionary to Learn when both are bound.
  void syncLearnFromDictionaryIfPossible() {
    final l = _learn;
    final d = _dictionary;
    if (l == null || d == null) return;
    mirrorDictionaryFiltersToLearn(d, l);
  }
}
