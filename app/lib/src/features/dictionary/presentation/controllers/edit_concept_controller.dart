import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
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
  final List<ScriptLemmaEditState> scriptStates;
  bool autogenerate;

  LanguageLemmaEditState({
    required this.languageCode,
    required this.cardId,
    required this.scriptStates,
    required this.autogenerate,
  });

  ScriptLemmaEditState get defaultScriptState => scriptStates
      .firstWhere((state) => state.isDefault, orElse: () => scriptStates.first);

  String get originalPhrase => defaultScriptState.originalText;

  bool get phraseChanged => scriptStates.any((state) => state.textChanged);

  bool get hasMissingScriptText =>
      scriptStates.any((state) => state.textController.text.trim().isEmpty);
}

class ScriptLemmaEditState {
  final String scriptCode;
  final String scriptName;
  final String scriptType;
  final bool isDefault;
  final int learningOrder;
  final bool showInApp;
  final TextEditingController textController;
  final String originalText;

  ScriptLemmaEditState({
    required this.scriptCode,
    required this.scriptName,
    required this.scriptType,
    required this.isDefault,
    required this.learningOrder,
    this.showInApp = true,
    required this.textController,
    required this.originalText,
  });

  bool get textChanged => textController.text.trim() != originalText.trim();
}

class EditConceptController extends ChangeNotifier {
  final PairedDictionaryItem item;
  final TopicsProvider topicsProvider;
  final AuthProvider authProvider;
  final TextEditingController termController;
  final TextEditingController descriptionController;
  final TextEditingController attributionController;
  List<Topic> selectedTopics = [];

  /// Where the card lives: as picked, and as saved.
  late CardKind _kind = item.kind;
  late CardKind _savedKind = item.kind;
  bool _moved = false;

  /// The decks picked under a subject, kept while the other one is shown.
  final Map<CardKind, List<Topic>> _selectionByKind = {};
  DateTime? photoCreatedAt;
  PendingImageSelection? pendingImageSelection;
  bool isLoading = false;
  String? errorMessage;
  final List<LanguageLemmaEditState> languageLemmaStates = [];
  late final List<String> _languagesToEdit;
  bool _isDisposed = false;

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
    unawaited(_reloadLanguageStatesFromApi());
    topicsProvider.addListener(_onTopicsChanged);
    authProvider.addListener(_onAuthChanged);
    _updateTopics();
  }

  void _initializeLanguageStates() {
    _languagesToEdit = item.cards
        .map((card) => card.languageCode.trim().toLowerCase())
        .where((code) => code.isNotEmpty)
        .toSet()
        .toList();
    _setLanguageStatesFromCards(item.cards, notify: false);
  }

  List<ScriptLemmaEditState> _buildScriptStatesFromCard(DictionaryCard card) {
    final scriptStates = <ScriptLemmaEditState>[];
    final scriptTexts = List<DictionaryCardScriptText>.from(card.scriptTexts)
      ..sort((a, b) => a.learningOrder.compareTo(b.learningOrder));
    for (final scriptText in scriptTexts) {
      // Tengwar is not written by hand: it follows the Latin text.
      if (isTengwarScript(scriptText.scriptCode)) continue;
      scriptStates.add(
        ScriptLemmaEditState(
          scriptCode: scriptText.scriptCode,
          scriptName: scriptText.scriptName,
          scriptType: scriptText.scriptType,
          isDefault: scriptText.isDefault,
          learningOrder: scriptText.learningOrder,
          showInApp: scriptText.showInApp,
          textController: TextEditingController(text: scriptText.text),
          originalText: scriptText.text,
        ),
      );
    }
    return scriptStates;
  }

  void _setLanguageStatesFromCards(
    List<DictionaryCard> cards, {
    required bool notify,
  }) {
    for (final state in languageLemmaStates) {
      for (final scriptState in state.scriptStates) {
        scriptState.textController.dispose();
      }
    }
    languageLemmaStates.clear();

    final seen = <String>{};
    final uniqueCards = <DictionaryCard>[];
    for (final card in cards) {
      final code = card.languageCode.toLowerCase();
      if (seen.add(code)) {
        uniqueCards.add(card);
      }
    }
    for (final card in uniqueCards) {
      final scriptStates = _buildScriptStatesFromCard(card);
      if (scriptStates.isEmpty) continue;
      languageLemmaStates.add(
        LanguageLemmaEditState(
          languageCode: card.languageCode.toLowerCase(),
          cardId: card.id == 0 ? null : card.id,
          scriptStates: scriptStates,
          autogenerate: true,
        ),
      );
    }
    if (notify && !_isDisposed) {
      notifyListeners();
    }
  }

  Future<void> _reloadLanguageStatesFromApi() async {
    try {
      final lemmas = await DictionaryService.instance.getLemmasOnly(
        item.conceptId,
        _languagesToEdit,
        includeHiddenScripts: true,
      );
      if (_isDisposed || lemmas.isEmpty) return;
      final cards = lemmas
          .whereType<Map<String, dynamic>>()
          .map(DictionaryCard.fromJson)
          .toList();
      if (cards.isEmpty) return;
      _setLanguageStatesFromCards(cards, notify: true);
    } catch (_) {
      // Keep local state from initial item if fetch fails.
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
    _selectionByKind.clear();
    _initializeSelectedTopics();
    _updateTopics();
  }

  CardKind get kind => _kind;

  /// The subject Save has to move the card to; null when it stays.
  CardKind? get kindToMoveTo => _kind == _savedKind ? null : _kind;

  /// Its creator or an admin moves a card between Words and Phrases; one in a level deck stays.
  bool get canMoveKind {
    final user = authProvider.currentUser;
    if (user == null || !(user.isAdmin || item.userId == user.id)) return false;
    final ids = {for (final topic in item.topics) topic['id']};
    return !topicsProvider.topics.any((topic) => ids.contains(topic.id) && topic.isLevelDeck);
  }

  /// Offers the decks of [kind], with what was picked there before.
  void setKind(CardKind kind) {
    if (kind == _kind) return;
    _selectionByKind[_kind] = selectedTopics;
    _kind = kind;
    final kept = _selectionByKind[kind];
    if (kept != null) {
      final offered = {for (final topic in _getUserTopics()) topic.id};
      selectedTopics = [for (final topic in kept) if (offered.contains(topic.id)) topic];
    } else if (_moved) {
      selectedTopics = []; // the move took the card out of its decks
    } else {
      _initializeSelectedTopics();
    }
    notifyListeners();
  }

  /// Whether the card was moved since the editor opened.
  bool get moved => _moved;

  /// The card was moved to the picked subject; the move took it out of its decks.
  void markMoved() {
    _savedKind = _kind;
    _moved = true;
    _selectionByKind.clear();
  }

  /// The user's decks of the card's subject.
  List<Topic> _getUserTopics() {
    final userId = authProvider.currentUser?.id;
    if (userId == null) return [];
    return topicsProvider.topics
        .where((topic) =>
            topic.kind == _kind && (topic.userTopicOwner == true || topic.createdByUserId == userId))
        .toList();
  }

  /// Topic ids from the loaded card that are not shown in the picker (e.g. another
  /// user's deck when editing as admin). These must be sent back on save so they
  /// are not dropped server-side.
  List<int> _preservedTopicIds() {
    // A move drops every old deck.
    if (_moved || _kind != item.kind) return [];
    final editableIds = _getUserTopics().map((topic) => topic.id).toSet();
    return item.topics
        .map((topicMap) => topicMap['id'])
        .whereType<int>()
        .where((id) => !editableIds.contains(id))
        .toList();
  }

  @visibleForTesting
  List<int> get preservedTopicIds => _preservedTopicIds();

  List<int> _topicIdsForSave() {
    final ids = selectedTopics.map((topic) => topic.id).toSet();
    ids.addAll(_preservedTopicIds());
    return ids.toList();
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

  /// What to send for an optional text field: the trimmed [text] when it differs from
  /// [original] ("" clears it), null (left out, unchanged) when it does not.
  static String? editedField(String text, String? original) {
    final trimmed = text.trim();
    return trimmed == (original ?? '').trim() ? null : trimmed;
  }

  /// A save goes on after its drawer was swiped away.
  @override
  void notifyListeners() {
    if (!_isDisposed) super.notifyListeners();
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
    final userId = authProvider.currentUser?.id;

    try {
      await DictionaryService.instance.updateConcept(
        conceptId: item.conceptId,
        term: termController.text.trim(),
        description: editedField(
            descriptionController.text, item.conceptDescription),
        attribution: editedField(
            attributionController.text, item.conceptAttribution),
        topicIds: _topicIdsForSave(),
        updatePhotoMetadata: true,
        photoCreatedAt: photoCreatedAt,
      );

      if (userId != null) unawaited(CardsListStore.markDue(userId));
      FilterSheetTopicCountsRefresh.request(userId: item.userId);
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
    _isDisposed = true;
    topicsProvider.removeListener(_onTopicsChanged);
    authProvider.removeListener(_onAuthChanged);
    termController.dispose();
    descriptionController.dispose();
    attributionController.dispose();
    for (final state in languageLemmaStates) {
      for (final scriptState in state.scriptStates) {
        scriptState.textController.dispose();
      }
    }
    super.dispose();
  }
}
