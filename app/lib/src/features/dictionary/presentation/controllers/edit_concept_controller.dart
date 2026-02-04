import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

class EditConceptController extends ChangeNotifier {
  final PairedDictionaryItem item;
  final TopicsProvider topicsProvider;
  final AuthProvider authProvider;
  final TextEditingController termController;
  final TextEditingController descriptionController;
  final TextEditingController latitudeController;
  final TextEditingController longitudeController;
  List<Topic> selectedTopics = [];
  DateTime? photoCreatedAt;
  bool isLoading = false;
  String? errorMessage;

  EditConceptController({
    required this.item,
    required this.topicsProvider,
    required this.authProvider,
  }) : termController = TextEditingController(text: item.conceptTerm ?? ''),
        descriptionController = TextEditingController(text: item.conceptDescription ?? ''),
        latitudeController = TextEditingController(
          text: item.latitude != null ? item.latitude!.toString() : '',
        ),
        longitudeController = TextEditingController(
          text: item.longitude != null ? item.longitude!.toString() : '',
        ),
        photoCreatedAt = item.photoCreatedAt {
    // Initialize selected topics from item.topics
    _initializeSelectedTopics();
    topicsProvider.addListener(_onTopicsChanged);
    authProvider.addListener(_onAuthChanged);
    _updateTopics();
  }
  
  void _initializeSelectedTopics() {
    // Get topic IDs from item.topics (list of maps with id, name, icon)
    final topicIds = item.topics.map((topicMap) => topicMap['id'] as int).toList();
    // Find matching topics from filtered topics (only user's topics)
    final userTopics = _getUserTopics();
    selectedTopics = userTopics.where((topic) => topicIds.contains(topic.id)).toList();
  }
  
  void _onAuthChanged() {
    // Re-initialize selected topics when auth changes
    _initializeSelectedTopics();
    _updateTopics();
  }
  
  List<Topic> _getUserTopics() {
    final userId = authProvider.currentUser?.id;
    if (userId == null) return [];
    return topicsProvider.topics.where((topic) => topic.createdByUserId == userId).toList();
  }
  
  // Only show topics created by the current user
  List<Topic> get topics => _getUserTopics();
  bool get isLoadingTopics => topicsProvider.isLoading;
  
  void _onTopicsChanged() {
    // Re-initialize selected topics to ensure they're still valid
    // (remove any that are no longer in the available topics)
    final userTopics = _getUserTopics();
    selectedTopics.removeWhere((selected) => !userTopics.any((t) => t.id == selected.id));
    _updateTopics();
  }
  
  void _updateTopics() {
    notifyListeners();
  }

  void setSelectedTopics(List<Topic> topics) {
    if (selectedTopics != topics) {
      selectedTopics = List<Topic>.from(topics);
      notifyListeners();
    }
  }

  void toggleTopic(Topic topic) {
    final index = selectedTopics.indexWhere((t) => t.id == topic.id);
    if (index >= 0) {
      selectedTopics.removeAt(index);
    } else {
      selectedTopics.add(topic);
    }
    notifyListeners();
  }

  void removeSelectedTopic(Topic topic) {
    selectedTopics.removeWhere((t) => t.id == topic.id);
    notifyListeners();
  }

  void setPhotoCreatedAt(DateTime? value) {
    if (photoCreatedAt != value) {
      photoCreatedAt = value;
      notifyListeners();
    }
  }

  void clearPhotoCreatedAt() {
    setPhotoCreatedAt(null);
  }

  double? _parseCoordinate(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed);
  }

  Future<bool> updateConcept() async {
    if (termController.text.trim().isEmpty) {
      errorMessage = 'Term cannot be empty';
      notifyListeners();
      return false;
    }

    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final lat = _parseCoordinate(latitudeController.text);
      final lon = _parseCoordinate(longitudeController.text);
      if (latitudeController.text.trim().isNotEmpty && lat == null) {
        errorMessage = 'Please enter a valid latitude (e.g. 50.85)';
        isLoading = false;
        notifyListeners();
        return false;
      }
      if (longitudeController.text.trim().isNotEmpty && lon == null) {
        errorMessage = 'Please enter a valid longitude (e.g. 4.35)';
        isLoading = false;
        notifyListeners();
        return false;
      }

      await DictionaryService.instance.updateConcept(
        conceptId: item.conceptId,
        term: termController.text.trim(),
        description: descriptionController.text.trim().isEmpty 
            ? null 
            : descriptionController.text.trim(),
        topicIds: selectedTopics.map((t) => t.id).toList(),
        updatePhotoMetadata: true,
        photoCreatedAt: photoCreatedAt,
        latitude: lat,
        longitude: lon,
      );

      isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      isLoading = false;
      errorMessage = 'Error updating concept: ${e.toString()}';
      notifyListeners();
      return false;
    }
  }

  @override
  void dispose() {
    topicsProvider.removeListener(_onTopicsChanged);
    authProvider.removeListener(_onAuthChanged);
    termController.dispose();
    descriptionController.dispose();
    latitudeController.dispose();
    longitudeController.dispose();
    super.dispose();
  }
}

