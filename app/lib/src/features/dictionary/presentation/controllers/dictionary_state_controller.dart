import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

enum SortOption {
  alphabetical,
  timeCreatedRecentFirst,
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
  
  void addItems(List<PairedDictionaryItem> items) {
    _pairedItems.addAll(items);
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
        (option == SortOption.alphabetical && _alphabeticalSortLanguageCode != firstVisibleLanguage)) {
      _sortOption = option;
      if (option == SortOption.alphabetical) {
        _alphabeticalSortLanguageCode = firstVisibleLanguage;
      } else {
        _alphabeticalSortLanguageCode = null;
      }
      notifyListeners();
    }
  }
  
  String getSortByParameter() {
    switch (_sortOption) {
      case SortOption.alphabetical:
        return 'alphabetical';
      case SortOption.timeCreatedRecentFirst:
        return 'recent';
      case SortOption.random:
        return 'random';
    }
  }
  
  void applySorting(List<String> visibleLanguageCodes) {
    // Only apply client-side sorting for alphabetical sorts
    // Recent and random sorts are handled server-side
    switch (_sortOption) {
      case SortOption.alphabetical:
        if (_alphabeticalSortLanguageCode != null) {
          _pairedItems.sort((a, b) {
            // Get lemma for the first visible language
            final aCard = a.getCardByLanguage(_alphabeticalSortLanguageCode!);
            final bCard = b.getCardByLanguage(_alphabeticalSortLanguageCode!);
            
            // Get translation text, fallback to empty string if lemma not found
            final aText = aCard?.translation.toLowerCase().trim() ?? '';
            final bText = bCard?.translation.toLowerCase().trim() ?? '';
            
            return aText.compareTo(bText);
          });
        }
        break;
      case SortOption.timeCreatedRecentFirst:
        // Server-side sorting - no client-side sorting needed
        break;
      case SortOption.random:
        // Server-side sorting - no client-side sorting needed
        break;
    }
    notifyListeners();
  }
}
