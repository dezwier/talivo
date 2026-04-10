import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

enum SortOption {
  alphabetical,
  timeCreatedRecentFirst,
  topicIsland,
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
  SortOption _sortOption = SortOption.alphabetical;
  String? _alphabeticalSortLanguageCode; // Language code to sort by when alphabetical is selected
  bool _sortReversed = false; // Reverse order for alphabetical, recent, or topic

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
  bool get sortReversed => _sortReversed;
  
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
  
  void addItems(List<PairedDictionaryItem> items) {
    _pairedItems.addAll(items);
    notifyListeners();
  }

  void replaceItemByConceptId(PairedDictionaryItem item) {
    final index = _pairedItems.indexWhere((e) => e.conceptId == item.conceptId);
    if (index < 0) return;
    _pairedItems[index] = item;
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
  
  void setSortOption(SortOption option, {String? firstVisibleLanguage}) {
    if (_sortOption != option ||
        (option == SortOption.alphabetical &&
            _alphabeticalSortLanguageCode != firstVisibleLanguage)) {
      _sortOption = option;
      if (option == SortOption.alphabetical) {
        _alphabeticalSortLanguageCode = firstVisibleLanguage;
      } else {
        _alphabeticalSortLanguageCode = null;
      }
      notifyListeners();
    }
  }

  void setSortReversed(bool reversed) {
    if (_sortReversed != reversed) {
      _sortReversed = reversed;
      notifyListeners();
    }
  }

  String getSortByParameter() {
    switch (_sortOption) {
      case SortOption.alphabetical:
        return _sortReversed ? 'alphabetical_desc' : 'alphabetical';
      case SortOption.timeCreatedRecentFirst:
        return _sortReversed ? 'recent_asc' : 'recent';
      case SortOption.topicIsland:
        return _sortReversed ? 'topic_desc' : 'topic';
      case SortOption.random:
        return 'random';
    }
  }

  void applySorting(List<String> visibleLanguageCodes) {
    // Only apply client-side sorting for alphabetical sorts
    // Recent, topic, and random sorts are handled server-side
    switch (_sortOption) {
      case SortOption.alphabetical:
        if (_alphabeticalSortLanguageCode != null) {
          final ascending = !_sortReversed;
          _pairedItems.sort((a, b) {
            final aCard = a.getCardByLanguage(_alphabeticalSortLanguageCode!);
            final bCard = b.getCardByLanguage(_alphabeticalSortLanguageCode!);
            final aText = aCard?.translation.toLowerCase().trim() ?? '';
            final bText = bCard?.translation.toLowerCase().trim() ?? '';
            final cmp = aText.compareTo(bText);
            return ascending ? cmp : -cmp;
          });
        }
        break;
      case SortOption.timeCreatedRecentFirst:
      case SortOption.topicIsland:
      case SortOption.random:
        // Server-side sorting - no client-side sorting needed
        break;
    }
    notifyListeners();
  }
}
