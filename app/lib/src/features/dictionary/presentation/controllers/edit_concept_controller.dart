import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

class PendingImageSelection {
  final Uint8List bytes;
  final String filename;
  final DateTime? photoCreatedAt;

  const PendingImageSelection({
    required this.bytes,
    required this.filename,
    this.photoCreatedAt,
  });
}

class LanguageLemmaEditState {
  final String languageCode;
  final int? cardId;
  final TextEditingController phraseController;
  bool autogenerate;
  final String originalPhrase;

  LanguageLemmaEditState({
    required this.languageCode,
    required this.cardId,
    required this.phraseController,
    required this.autogenerate,
    required this.originalPhrase,
  });

  bool get phraseChanged =>
      phraseController.text.trim() != originalPhrase.trim();
}

class EditConceptController extends ChangeNotifier {
  final PairedDictionaryItem item;
  final TopicsProvider topicsProvider;
  final AuthProvider authProvider;
  final TextEditingController termController;
  final TextEditingController descriptionController;
  final TextEditingController attributionController;
  List<Topic> selectedTopics = [];
  DateTime? photoCreatedAt;
  PendingImageSelection? pendingImageSelection;
  bool isLoading = false;
  String? errorMessage;
  final List<LanguageLemmaEditState> languageLemmaStates = [];

  EditConceptController({
    required this.item,
    required this.topicsProvider,
    required this.authProvider,
  })  : termController = TextEditingController(text: item.conceptTerm ?? ''),
        descriptionController =
            TextEditingController(text: item.conceptDescription ?? ''),
        attributionController =
            TextEditingController(text: item.conceptAttribution ?? ''),
        photoCreatedAt = item.photoCreatedAt {
    // Initialize selected topics from item.topics
    _initializeSelectedTopics();
    _initializeLanguageStates();
    topicsProvider.addListener(_onTopicsChanged);
    authProvider.addListener(_onAuthChanged);
    _updateTopics();
  }

  void _initializeLanguageStates() {
    final seen = <String>{};
    final cards = <DictionaryCard>[];
    for (final card in item.cards) {
      final code = card.languageCode.toLowerCase();
      if (seen.add(code)) {
        cards.add(card);
      }
    }
    for (final card in cards) {
      languageLemmaStates.add(
        LanguageLemmaEditState(
          languageCode: card.languageCode.toLowerCase(),
          cardId: card.id == 0 ? null : card.id,
          phraseController: TextEditingController(text: card.translation),
          autogenerate: true,
          originalPhrase: card.translation,
        ),
      );
    }
  }

  void _initializeSelectedTopics() {
    // Get topic IDs from item.topics (list of maps with id, name, icon)
    final topicIds =
        item.topics.map((topicMap) => topicMap['id'] as int).toList();
    // Find matching topics from filtered topics (only user's topics)
    final userTopics = _getUserTopics();
    selectedTopics =
        userTopics.where((topic) => topicIds.contains(topic.id)).toList();
  }

  void _onAuthChanged() {
    // Re-initialize selected topics when auth changes
    _initializeSelectedTopics();
    _updateTopics();
  }

  List<Topic> _getUserTopics() {
    final userId = authProvider.currentUser?.id;
    if (userId == null) return [];
    return topicsProvider.topics
        .where((topic) =>
            topic.userTopicOwner == true || topic.createdByUserId == userId)
        .toList();
  }

  /// Topics the user can assign concepts to (first owner or co-owner).
  List<Topic> get topics => _getUserTopics();
  bool get isLoadingTopics => topicsProvider.isLoading;

  void _onTopicsChanged() {
    // Re-initialize selected topics to ensure they're still valid
    // (remove any that are no longer in the available topics)
    final userTopics = _getUserTopics();
    selectedTopics
        .removeWhere((selected) => !userTopics.any((t) => t.id == selected.id));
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

  void setPendingImage(PendingImageSelection? pending) {
    pendingImageSelection = pending;
    if (pending?.photoCreatedAt != null) {
      photoCreatedAt = pending!.photoCreatedAt;
    }
    notifyListeners();
  }

  void setLanguageAutogenerate(String languageCode, bool value) {
    LanguageLemmaEditState? state;
    for (final candidate in languageLemmaStates) {
      if (candidate.languageCode.toLowerCase() == languageCode.toLowerCase()) {
        state = candidate;
        break;
      }
    }
    if (state == null) return;
    if (state.autogenerate == value) return;
    state.autogenerate = value;
    notifyListeners();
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
      await DictionaryService.instance.updateConcept(
        conceptId: item.conceptId,
        term: termController.text.trim(),
        description: descriptionController.text.trim().isEmpty
            ? null
            : descriptionController.text.trim(),
        attribution: attributionController.text.trim().isEmpty
            ? null
            : attributionController.text.trim(),
        topicIds: selectedTopics.map((t) => t.id).toList(),
        updatePhotoMetadata: true,
        photoCreatedAt: photoCreatedAt,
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
    attributionController.dispose();
    for (final state in languageLemmaStates) {
      state.phraseController.dispose();
    }
    super.dispose();
  }
}
