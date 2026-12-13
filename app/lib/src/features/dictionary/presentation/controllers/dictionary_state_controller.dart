import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_sort_language.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

enum SortOption {
  /// Vocab packs in their own order (level, pack, position); other cards after them.
  packOrder,
  alphabetical,
  timeCreatedRecentFirst,
  timeCreatedOldFirst,
  random,
}

/// Controller for managing dictionary state: items, loading, pagination, and sorting.
class DictionaryStateController extends ChangeNotifier {
  List<PairedDictionaryItem> _pairedItems = [];
  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _isLoadingMore = false;
  String? _errorMessage;
  
  // Pagination state
  int _currentPage = 1;
  int _totalItems = 0;
  bool _hasNextPage = false;
  static const int _pageSize = 20;
  
  // Sort state
  SortOption _sortOption = SortOption.packOrder;
  String? _alphabeticalSortLanguageCode; // Language code to sort by when alphabetical is selected

  // Getters
  List<PairedDictionaryItem> get pairedItems => _pairedItems;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isLoadingMore => _isLoadingMore;
  String? get errorMessage => _errorMessage;
  int get currentPage => _currentPage;
  int get totalItems => _totalItems > 0 ? _totalItems : _pairedItems.length;
  bool get hasNextPage => _hasNextPage;
  static int get pageSize => _pageSize;
  SortOption get sortOption => _sortOption;
  String? get alphabeticalSortLanguageCode => _alphabeticalSortLanguageCode;
  
  // Setters
  void setLoading(bool loading) {
    if (_isLoading != loading) {
      _isLoading = loading;
      notifyListeners();
    }
  }
  
  void setRefreshing(bool refreshing) {
    if (_isRefreshing != refreshing) {
      _isRefreshing = refreshing;
      notifyListeners();
    }
  }
  
  void setLoadingMore(bool loadingMore) {
    if (_isLoadingMore != loadingMore) {
      _isLoadingMore = loadingMore;
      notifyListeners();
    }
  }
  
  void setErrorMessage(String? error) {
    if (_errorMessage != error) {
      _errorMessage = error;
      notifyListeners();
    }
  }
  
  void setItems(List<PairedDictionaryItem> items) {
    _pairedItems = items;
    notifyListeners();
  }
  
  /// Appends a page; concepts already listed are skipped (the default random
  /// sort can repeat them across pages).
  void addItems(List<PairedDictionaryItem> items) {
    final listed = {for (final item in _pairedItems) item.conceptId};
    _pairedItems.addAll(items.where((item) => listed.add(item.conceptId)));
    notifyListeners();
  }

  void replaceItemByConceptId(PairedDictionaryItem item) {
    final index = _pairedItems.indexWhere((e) => e.conceptId == item.conceptId);
    if (index < 0) return;
    _pairedItems[index] = item;
    notifyListeners();
  }

  void prependItem(PairedDictionaryItem item) {
    _pairedItems.removeWhere((e) => e.conceptId == item.conceptId);
    _pairedItems.insert(0, item);
    notifyListeners();
  }

  void upsertItem(PairedDictionaryItem item) {
    final index = _pairedItems.indexWhere((e) => e.conceptId == item.conceptId);
    if (index >= 0) {
      _pairedItems[index] = item;
    } else {
      _pairedItems.insert(0, item);
    }
    notifyListeners();
  }

  void removeItemByConceptId(int conceptId) {
    final before = _pairedItems.length;
    _pairedItems.removeWhere((e) => e.conceptId == conceptId);
    if (_pairedItems.length != before) {
      notifyListeners();
    }
  }

  /// Updates lemma fields on an existing row in place; no-op if concept is missing.
  /// Concept metadata on [lemmaPayload] (attribution, photo date, topics, …) wins
  /// over stale row data so edit-drawer saves show up without a full reload.
  void updateLemmasForConcept(
    int conceptId,
    PairedDictionaryItem lemmaPayload,
  ) {
    final index = _pairedItems.indexWhere((e) => e.conceptId == conceptId);
    if (index < 0) return;
    _pairedItems[index] = _pairedItems[index]
        .withLemmaPayloadFrom(lemmaPayload)
        .mergeConceptMetadataFrom(lemmaPayload);
    notifyListeners();
  }
  
  void clearItems() {
    _pairedItems = [];
    notifyListeners();
  }
  
  void setPagination(int page, int total, bool hasNext) {
    _currentPage = page;
    _totalItems = total;
    _hasNextPage = hasNext;
    notifyListeners();
  }
  
  void resetPagination() {
    _currentPage = 1;
    notifyListeners();
  }
  
  void setSortOption(SortOption option) {
    if (_sortOption == option) return;
    _sortOption = option;
    if (option != SortOption.alphabetical) {
      _alphabeticalSortLanguageCode = null;
    }
    notifyListeners();
  }

  String getSortByParameter() {
    switch (_sortOption) {
      case SortOption.packOrder:
        return 'pack';
      case SortOption.alphabetical:
        return 'alphabetical';
      case SortOption.timeCreatedRecentFirst:
        return 'recent';
      case SortOption.timeCreatedOldFirst:
        return 'recent_asc';
      case SortOption.random:
        return 'random';
    }
  }

  void applySorting(
    List<String> visibleLanguageCodes, {
    String? sourceLanguageCode,
    String? targetLanguageCode,
  }) {
    // Only apply client-side sorting for alphabetical sorts
    // Recent and random sorts are handled server-side
    switch (_sortOption) {
      case SortOption.alphabetical:
        _alphabeticalSortLanguageCode = frontFaceLanguageForAlphabeticalSort(
          visibleLanguageCodesInOrder: visibleLanguageCodes,
          sourceLanguageCode: sourceLanguageCode,
          targetLanguageCode: targetLanguageCode,
        );
        // Order is defined entirely by the API (global sort, then pagination). Do not
        // re-sort loaded pages here — that would only reorder within the client buffer.
        break;
      case SortOption.timeCreatedRecentFirst:
      case SortOption.timeCreatedOldFirst:
      case SortOption.random:
      case SortOption.packOrder:
        // Server-side sorting - no client-side sorting needed
        break;
    }
    notifyListeners();
  }
}
