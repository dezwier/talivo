import 'dart:async';
import 'package:flutter/material.dart';

/// Controller for managing search functionality with debouncing.
class DictionarySearchController extends ChangeNotifier {
  String _searchQuery = '';
  Timer? _searchDebounceTimer;
  
  String get searchQuery => _searchQuery;
  
  void setSearchQuery(String query, {required VoidCallback onSearch}) {
    if (_searchQuery != query) {
      _searchQuery = query;
      
      // Cancel previous debounce timer
      _searchDebounceTimer?.cancel();
      
      // Debounce search API calls (wait 300ms after user stops typing)
      if (query.trim().isEmpty) {
        // If search is cleared, trigger reload immediately
        onSearch();
      } else {
        _searchDebounceTimer = Timer(const Duration(milliseconds: 300), () {
          onSearch();
        });
      }
      
      notifyListeners();
    }
  }
  
  void clearSearch() {
    _searchQuery = '';
    _searchDebounceTimer?.cancel();
    notifyListeners();
  }
  
  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
    super.dispose();
  }
}
