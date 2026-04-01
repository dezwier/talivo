import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/create/data/flashcard_service.dart';
import 'package:archipelago/src/features/shared/data/notifications_service.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'slidable_lemma_widget.dart';
import 'concept_image_widget.dart';
import 'concept_image_buttons.dart';
import 'concept_info_widget.dart';

/// Compact display of concept id, phrase, date and bin info (for below the image).
class _ConceptIdAndPhrase extends StatelessWidget {
  final PairedDictionaryItem item;
  final List<String>? binLines;

  const _ConceptIdAndPhrase({required this.item, this.binLines});

  static final _phraseStyle =
      (BuildContext context) => Theme.of(context).textTheme.bodySmall?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
          );

  @override
  Widget build(BuildContext context) {
    final phraseStyle = _phraseStyle(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((item.conceptAttribution != null &&
                  item.conceptAttribution!.trim().isNotEmpty) ||
              item.photoCreatedAt != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  (item.conceptAttribution != null &&
                          item.conceptAttribution!.trim().isNotEmpty)
                      ? item.conceptAttribution!.trim()
                      : DateFormat('dd-MM-yyyy').format(item.photoCreatedAt!),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5),
                      ),
                ),
              ],
            ),
          if (item.conceptTerm != null && item.conceptTerm!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              item.conceptTerm!,
              style: phraseStyle,
              softWrap: true,
            ),
          ],
          if (binLines != null && binLines!.isNotEmpty) ...[
            const SizedBox(height: 4),
            ...binLines!.map((line) => Padding(
                  padding: const EdgeInsets.only(bottom: 0),
                  child: Text(line, style: phraseStyle, softWrap: true),
                )),
          ],
        ],
      ),
    );
  }
}

/// A generic drawer widget that displays concept details based on a concept ID.
/// This widget can be used anywhere in the app to show concept information.
class ConceptDrawer extends StatefulWidget {
  final int conceptId;
  final Map<String, bool>? languageVisibility;
  final List<String>? languagesToShow;

  /// Learning (target) language code; used for header audio and info target card.
  final String? targetLanguageCode;

  /// Native (source) language code; IPA, description, and audio are hidden for this language only.
  final String? sourceLanguageCode;

  /// Called when user taps edit; receives the loaded item and an optional callback to reload
  /// the drawer when edit completed without phrase change (no lemma regen).
  final void Function(
      PairedDictionaryItem?, void Function()? onEditDoneWithoutRegen)? onEdit;

  /// Called when user taps delete; receives the loaded item (may be null if not loaded yet).
  final void Function(PairedDictionaryItem?)? onDelete;

  /// Called when user taps learn; receives the loaded item (may be null if not loaded yet).
  final void Function(PairedDictionaryItem?)? onLearn;
  final VoidCallback?
      onItemUpdated; // Called when item is updated (for parent to refresh)
  final int?
      userId; // Optional user ID, will be loaded from SharedPreferences if not provided
  /// When true, user can edit/delete cards even if not concept owner (e.g. topic shared with user).
  final bool canEditCardsInTopic;

  /// When set, refetch lemmas after this many ms (e.g. after worker finished generating).
  final int? refetchLemmasAfterMs;

  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when content is at top dismisses the sheet.
  final ScrollController? scrollController;

  const ConceptDrawer({
    super.key,
    required this.conceptId,
    this.languageVisibility,
    this.languagesToShow,
    this.targetLanguageCode,
    this.sourceLanguageCode,
    this.onEdit,
    this.onDelete,
    this.onLearn,
    this.onItemUpdated,
    this.userId,
    this.canEditCardsInTopic = false,
    this.refetchLemmasAfterMs,
    this.scrollController,
  });

  @override
  State<ConceptDrawer> createState() => _ConceptDrawerState();
}

class _ConceptDrawerState extends State<ConceptDrawer> {
  PairedDictionaryItem? _item;
  bool _isLoading = true;
  bool _isLoadingLemmas = true;
  bool _isLoadingTopic = false;
  String? _errorMessage;
  bool _isConceptNotFound = false;
  bool _isEditing = false;
  int? _userId;

  /// True while this concept is in CardProcessingStore; when it becomes false we refetch lemmas.
  bool _wasProcessingThisConcept = false;
  CardProcessingStore? _cardProcessingStore;

  // Partial data for progressive loading
  Map<String, dynamic>? _conceptData;
  List<dynamic>? _lemmasData;
  Map<String, dynamic>? _topicData;
  List<Map<String, dynamic>> _topicsList =
      []; // List of all topics for the concept

  // Default language visibility - show all languages if not provided
  Map<String, bool> _getLanguageVisibility() {
    if (widget.languageVisibility != null) {
      return widget.languageVisibility!;
    }
    // Default: show all languages that have cards
    if (_item == null) return {};
    final langCodes = _item!.cards.map((c) => c.languageCode).toSet().toList();
    return {for (var langCode in langCodes) langCode: true};
  }

  // Default languages to show - use all languages from item if not provided
  List<String> _getLanguagesToShow() {
    if (widget.languagesToShow != null) {
      return widget.languagesToShow!;
    }
    // Default: show all languages that have cards, in order
    if (_item == null) return [];
    return _item!.cards.map((c) => c.languageCode).toList();
  }

  /// Check if we should show placeholder (no concept data yet)
  bool _shouldShowPlaceholder() {
    return _item == null;
  }

  /// Check if we should show content area
  bool _shouldShowContent() {
    // Show content if we have lemmas data or if item is built
    return _lemmasData != null || _item != null;
  }

  static String _formatFutureDate(DateTime? date) {
    if (date == null) return 'Not scheduled';
    final now = DateTime.now();
    final difference = date.difference(now);
    if (difference.isNegative) return 'Overdue';
    if (difference.inDays == 0) {
      if (difference.inHours == 0) {
        if (difference.inMinutes == 0) return 'Now';
        return 'in ${difference.inMinutes}m';
      }
      final hours = difference.inHours;
      final minutes = difference.inMinutes.remainder(60);
      if (minutes == 0) return 'in ${hours}h';
      return 'in ${hours}h ${minutes}m';
    } else if (difference.inDays == 1) {
      return 'Tomorrow';
    } else if (difference.inDays < 7) {
      return 'in ${difference.inDays}d';
    } else if (difference.inDays < 30) {
      final weeks = (difference.inDays / 7).floor();
      return weeks == 1 ? 'in 1 week' : 'in $weeks weeks';
    } else if (difference.inDays < 365) {
      final months = (difference.inDays / 30).floor();
      return months == 1 ? 'in 1 month' : 'in $months months';
    } else {
      final years = (difference.inDays / 365).floor();
      return years == 1 ? 'in 1 year' : 'in $years years';
    }
  }

  /// Bin info for concept header: only the learning (target) language.
  String _buildLemmaInfoTooltip() {
    if (_item == null) return '';
    final targetLang = widget.targetLanguageCode;
    if (targetLang == null || targetLang.isEmpty) return '';
    final card = _item!.getCardByLanguage(targetLang);
    if (card == null) return '';
    final hasUserData = card.userLemmaId != null;
    final bin = card.leitnerBin?.toString() ?? (hasUserData ? '0' : 'NA');
    final next = hasUserData ? _formatFutureDate(card.nextReviewAt) : 'NA';
    return (bin != 'NA') ? 'Bin $bin · review $next' : '';
  }

  bool _shouldShowLearnButton() {
    if (_item == null) return false;
    final targetLang = widget.targetLanguageCode;
    if (targetLang == null || targetLang.isEmpty) return true;
    final targetCard = _item!.getCardByLanguage(targetLang);
    if (targetCard == null)
      return false; // Don't show when learning language not generated yet
    final bin = targetCard.leitnerBin;
    return bin == null || bin < 1;
  }

  Future<void> _openTopicDrawer(BuildContext context, int topicId) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;

    if (currentUser == null) return;

    final topic = await TopicService.getTopic(topicId);
    if (!context.mounted) return;
    if (topic == null) {
      AppSnackbar.showError(
          context, AppLocalizations.of(context)!.topicsCouldNotLoadTopic);
      return;
    }

    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
    );
  }

  @override
  void initState() {
    super.initState();
    _cardProcessingStore =
        Provider.of<CardProcessingStore>(context, listen: false);
    _cardProcessingStore!.addListener(_onCardProcessingStoreChanged);
    _loadUserId().then((_) => _loadConcept());
    if (widget.refetchLemmasAfterMs != null &&
        widget.refetchLemmasAfterMs! > 0) {
      Future.delayed(Duration(milliseconds: widget.refetchLemmasAfterMs!), () {
        if (mounted) _refetchLemmasOnly();
      });
    }
  }

  @override
  void dispose() {
    _cardProcessingStore?.removeListener(_onCardProcessingStoreChanged);
    super.dispose();
  }

  void _onCardProcessingStoreChanged() {
    if (!mounted) return;
    final store = _cardProcessingStore!;
    if (store.isBeingProcessed(widget.conceptId)) {
      setState(() => _wasProcessingThisConcept = true);
    } else if (_wasProcessingThisConcept) {
      setState(() => _wasProcessingThisConcept = false);
      _loadConcept();
    }
  }

  /// Refetch only lemmas (e.g. after worker has finished writing).
  Future<void> _refetchLemmasOnly() async {
    if (!mounted || _userId == null) return;
    List<String> visibleLanguageCodes = [];
    if (widget.languageVisibility != null) {
      visibleLanguageCodes = widget.languageVisibility!.entries
          .where((entry) => entry.value)
          .map((entry) => entry.key)
          .toList();
    }
    try {
      final lemmasData = await DictionaryService.instance.getLemmasOnly(
        widget.conceptId,
        visibleLanguageCodes,
        userId: _userId,
        nativeLanguageCode: widget.sourceLanguageCode,
      );
      if (!mounted) return;
      setState(() {
        _lemmasData = lemmasData;
      });
      _tryBuildItem();
    } catch (_) {}
  }

  Future<void> _loadUserId() async {
    // Use provided userId or load from SharedPreferences
    if (widget.userId != null) {
      _userId = widget.userId;
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final userJson = prefs.getString('current_user');
      if (userJson != null) {
        final userMap = jsonDecode(userJson) as Map<String, dynamic>;
        _userId = userMap['id'] as int?;
      }
    } catch (e) {
      // If loading fails, continue without userId
      _userId = null;
    }
  }

  Future<void> _loadConcept() async {
    setState(() {
      _isLoading = true;
      _isLoadingLemmas = true;
      _isLoadingTopic = false;
      _errorMessage = null;
      _isConceptNotFound = false;
      _conceptData = null;
      _lemmasData = null;
      _topicData = null;
      _topicsList = [];
    });

    // Get visible language codes for the API call
    List<String> visibleLanguageCodes = [];
    if (widget.languageVisibility != null) {
      visibleLanguageCodes = widget.languageVisibility!.entries
          .where((entry) => entry.value)
          .map((entry) => entry.key)
          .toList();
    }

    // Start all API calls in parallel for faster loading
    final conceptFuture =
        DictionaryService.instance.getConceptDataOnly(widget.conceptId);
    final lemmasFuture = DictionaryService.instance.getLemmasOnly(
      widget.conceptId,
      visibleLanguageCodes,
      userId: _userId,
      nativeLanguageCode: widget.sourceLanguageCode,
    );

    // Handle concept data (needed first to check for topic_id)
    conceptFuture.then((conceptData) {
      if (!mounted) return;

      setState(() {
        _conceptData = conceptData;
      });

      // Build partial item immediately with concept data
      _tryBuildItem();

      // Fetch all topics for this concept
      final topicIds =
          (conceptData['topic_ids'] as List<dynamic>?)?.cast<int>() ?? [];
      if (topicIds.isNotEmpty) {
        setState(() {
          _isLoadingTopic = true;
        });

        // Fetch all topics in parallel
        final topicFutures = topicIds
            .map((topicId) =>
                DictionaryService.instance.getTopicDataOnly(topicId))
            .toList();

        Future.wait(topicFutures).then((topicResults) {
          if (!mounted) return;

          final topicsList = <Map<String, dynamic>>[];
          for (final topicResult in topicResults) {
            if (topicResult != null) {
              topicsList.add({
                'id': topicResult['id'] as int,
                'name': topicResult['name'] as String? ?? '',
                'icon': topicResult['icon'] as String?,
              });
            }
          }

          setState(() {
            _topicsList = topicsList;
            // Set first topic for backward compatibility
            _topicData = topicsList.isNotEmpty ? topicsList[0] : null;
            _isLoadingTopic = false;
          });

          // Update item with topic data
          _tryBuildItem();
        }).catchError((e) {
          if (!mounted) return;
          setState(() {
            _isLoadingTopic = false;
            // Topic data failed to load, but still try to build item (topic fields will be null)
            _tryBuildItem();
          });
        });
      } else {
        setState(() {
          _isLoadingTopic = false;
        });
      }
    }).catchError((e) {
      if (!mounted) return;
      final msg = e.toString();
      setState(() {
        _errorMessage = 'Error loading concept: $msg';
        _isConceptNotFound = msg.toLowerCase().contains('concept not found');
        _isLoading = false;
      });
    });

    // Handle lemmas data
    lemmasFuture.then((lemmasData) {
      if (!mounted) return;

      setState(() {
        _lemmasData = lemmasData;
        _isLoadingLemmas = false;
      });
      _tryBuildItem();
    }).catchError((e) {
      if (!mounted) return;
      final msg = e.toString();
      setState(() {
        _isLoadingLemmas = false;
        if (_conceptData == null) {
          _errorMessage = 'Error loading lemmas: $msg';
          _isConceptNotFound = msg.toLowerCase().contains('concept not found');
          _isLoading = false;
        }
      });
    });
  }

  /// Try to build the PairedDictionaryItem when we have enough data
  /// Can build partial item with just concept data, then update as more data arrives
  void _tryBuildItem() {
    // Need at least concept data to build a partial item
    if (_conceptData == null) {
      return;
    }

    try {
      // Extract topic information
      String? topicName;
      String? topicDescription;
      String? topicIcon;
      final topicId = _conceptData!['topic_id'] as int?;

      // Try to get topic info from fetched topic data first
      if (_topicData != null) {
        final name = _topicData!['name'] as String?;
        final description = _topicData!['description'] as String?;
        final icon = _topicData!['icon'] as String?;
        // Only set if not null and not empty
        topicName = (name != null && name.isNotEmpty) ? name : null;
        topicDescription = (description != null && description.isNotEmpty)
            ? description
            : null;
        topicIcon = (icon != null && icon.isNotEmpty) ? icon : null;
      }
      // Fallback: check if concept data already includes topic info (for backward compatibility)
      else if (_conceptData!.containsKey('topic_name')) {
        final name = _conceptData!['topic_name'] as String?;
        final description = _conceptData!['topic_description'] as String?;
        final icon = _conceptData!['topic_icon'] as String?;
        // Only set if not null and not empty
        topicName = (name != null && name.isNotEmpty) ? name : null;
        topicDescription = (description != null && description.isNotEmpty)
            ? description
            : null;
        topicIcon = (icon != null && icon.isNotEmpty) ? icon : null;
      }

      // Deduplicate lemmas by language_code (first occurrence only) to avoid duplicate sections
      final rawLemmas = _lemmasData ?? [];
      final seenLangCodes = <String>{};
      final dedupedLemmas = rawLemmas.where((lemma) {
        final lang =
            (lemma as Map<String, dynamic>)['language_code'] as String?;
        if (lang == null) return true;
        return seenLangCodes.add(lang.toLowerCase());
      }).toList();

      // Construct PairedDictionaryItem format
      // Concept is phrase-only (term, description, etc.)
      final itemData = <String, dynamic>{
        'concept_id': widget.conceptId,
        'user_id': _conceptData!['user_id'],
        'lemmas': dedupedLemmas,
        'concept_term': _conceptData!['term'],
        'concept_description': _conceptData!['description'],
        'concept_attribution': _conceptData!['attribution'],
        'image_url': _conceptData!['image_url'],
        'image_path_1': _conceptData!['image_path_1'],
        'photo_created_at': _conceptData!['photo_created_at'],
        'topic_id': topicId,
        'topic_name': topicName,
        'topic_description': topicDescription,
        'topic_icon': topicIcon,
        'topics': _topicsList, // Include all topics list
      };

      if (mounted) {
        setState(() {
          _item = PairedDictionaryItem.fromJson(itemData);
          // Only mark as fully loaded when we have both concept and lemmas, and topic is loaded (if it exists)
          final hasTopicId = _conceptData!['topic_id'] != null;
          final topicLoaded = !hasTopicId || !_isLoadingTopic;
          if (_lemmasData != null && topicLoaded) {
            _isLoading = false;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error building concept item: ${e.toString()}';
          _isLoading = false;
        });
      }
    }
  }

  void _handleSave() {
    setState(() {
      _isEditing = false;
    });
  }

  void _handleCancel() {
    setState(() {
      _isEditing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = widget.scrollController != null
            ? constraints.maxHeight
            : screenHeight * 0.9;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_isConceptNotFound) ...[
                          Icon(
                            Icons.help_outline_rounded,
                            size: 48,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            AppLocalizations.of(context)!
                                .dictionaryConceptCardNotFound,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            AppLocalizations.of(context)!
                                .dictionaryConceptCardDeletedHint,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.7),
                                ),
                            textAlign: TextAlign.center,
                          ),
                        ] else
                          Text(
                            _errorMessage!,
                            style: Theme.of(context).textTheme.bodyLarge,
                            textAlign: TextAlign.center,
                          ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadConcept,
                          child:
                              Text(AppLocalizations.of(context)!.commonRetry),
                        ),
                      ],
                    ),
                  ),
                )
              : _item == null && !_isLoading
                  ? Center(
                      child: Text(AppLocalizations.of(context)!
                          .dictionaryConceptNotFound))
                  : Consumer<CardProcessingStore>(
                      builder: (context, store, _) {
                        final isBeingProcessed =
                            store.isBeingProcessed(widget.conceptId);
                        if (isBeingProcessed &&
                            _item != null &&
                            !_wasProcessingThisConcept) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted &&
                                store.isBeingProcessed(widget.conceptId)) {
                              setState(() => _wasProcessingThisConcept = true);
                            }
                          });
                        }
                        return SingleChildScrollView(
                          controller: widget.scrollController,
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Drag handle
                              Container(
                                margin: const EdgeInsets.only(top: 8),
                                width: 40,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.3),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(height: 20),
                              if (isBeingProcessed && _item != null) ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16.0),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primaryContainer
                                          .withValues(alpha: 0.6),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                              Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Text(
                                          AppLocalizations.of(context)!
                                              .dictionaryConceptCardBeingUpdated,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onPrimaryContainer,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              // Images and buttons layout
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16.0),
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final contentWidth = constraints.maxWidth;
                                    final imageSize = contentWidth * 0.8;
                                    return _shouldShowPlaceholder()
                                        ? Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  // Placeholder for image - 70% width, square
                                                  SizedBox(
                                                    width: imageSize,
                                                    height: imageSize,
                                                    child: Container(
                                                      decoration: BoxDecoration(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .surfaceContainerHighest
                                                            .withValues(
                                                                alpha: 0.3),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  // Placeholder for category icon + buttons on right
                                                  Expanded(
                                                    child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Container(
                                                          width: 32,
                                                          height: 32,
                                                          decoration:
                                                              BoxDecoration(
                                                            color: Theme.of(
                                                                    context)
                                                                .colorScheme
                                                                .surfaceContainerHighest
                                                                .withValues(
                                                                    alpha: 0.3),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        8),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            height: 8),
                                                        Container(
                                                          height: 36,
                                                          decoration:
                                                              BoxDecoration(
                                                            color: Theme.of(
                                                                    context)
                                                                .colorScheme
                                                                .surfaceContainerHighest
                                                                .withValues(
                                                                    alpha: 0.3),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        8),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 12),
                                              // Placeholder for concept info below
                                              Container(
                                                height: 48,
                                                decoration: BoxDecoration(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .surfaceContainerHighest
                                                      .withValues(alpha: 0.3),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                              ),
                                            ],
                                          )
                                        : _item != null && _isEditing
                                            ? Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  // Concept info (attribution/date, phrase, datetime, category)
                                                  ConceptInfoWidget(
                                                    item: _item!,
                                                  ),
                                                  const SizedBox(height: 12),
                                                  // Images below
                                                  ConceptImageWidget(
                                                    item: _item!,
                                                    size: imageSize,
                                                    onItemUpdated:
                                                        (updatedItem) {
                                                      setState(() {
                                                        _item = updatedItem;
                                                      });
                                                      widget.onItemUpdated
                                                          ?.call();
                                                    },
                                                    onUploadComplete:
                                                        _loadConcept,
                                                    showEditButtons: false,
                                                    onEditButtonsChanged: () {},
                                                  ),
                                                  const SizedBox(height: 12),
                                                  // Action buttons horizontally below - concept-level edit/delete.
                                                  // Shown for any logged-in user; backend enforces final permissions.
                                                  if (_item != null &&
                                                      _userId != null)
                                                    DictionaryActionButtons(
                                                      isEditing: _isEditing,
                                                      onEdit: isBeingProcessed
                                                          ? null
                                                          : () {
                                                              widget.onEdit?.call(
                                                                  _item,
                                                                  () =>
                                                                      _loadConcept());
                                                            },
                                                      onSave: _handleSave,
                                                      onCancel: _handleCancel,
                                                      onDelete: isBeingProcessed
                                                          ? null
                                                          : () {
                                                              widget.onDelete
                                                                  ?.call(_item);
                                                            },
                                                    ),
                                                ],
                                              )
                                            : Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      // Image on left - 80% width, square
                                                      SizedBox(
                                                        width: imageSize,
                                                        height: imageSize,
                                                        child:
                                                            ConceptImageWidget(
                                                          item: _item!,
                                                          size: imageSize,
                                                          onItemUpdated:
                                                              (updatedItem) {
                                                            setState(() {
                                                              _item =
                                                                  updatedItem;
                                                            });
                                                            widget.onItemUpdated
                                                                ?.call();
                                                          },
                                                          onUploadComplete:
                                                              _loadConcept,
                                                          showEditButtons:
                                                              false,
                                                          onEditButtonsChanged:
                                                              () {},
                                                        ),
                                                      ),
                                                      const SizedBox(width: 12),
                                                      // Right: category icon + edit & delete only
                                                      Expanded(
                                                        child: Column(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            if (_item!.topics
                                                                .isNotEmpty)
                                                              Padding(
                                                                padding:
                                                                    const EdgeInsets
                                                                        .only(
                                                                        bottom:
                                                                            1.0),
                                                                child: Column(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  crossAxisAlignment:
                                                                      CrossAxisAlignment
                                                                          .start,
                                                                  children: _item!
                                                                      .topics
                                                                      .take(5)
                                                                      .map<Widget>(
                                                                          (t) {
                                                                    final topicId =
                                                                        t['id']
                                                                            as int?;
                                                                    final icon =
                                                                        t['icon'];
                                                                    final iconStr = (icon
                                                                                is String &&
                                                                            icon.isNotEmpty)
                                                                        ? icon
                                                                        : '📁';
                                                                    return Padding(
                                                                      padding: const EdgeInsets
                                                                          .only(
                                                                          bottom:
                                                                              8.0),
                                                                      child:
                                                                          SizedBox(
                                                                        width:
                                                                            32,
                                                                        height:
                                                                            30,
                                                                        child:
                                                                            OutlinedButton(
                                                                          onPressed: topicId == null
                                                                              ? null
                                                                              : () => _openTopicDrawer(context, topicId),
                                                                          style:
                                                                              OutlinedButton.styleFrom(
                                                                            padding:
                                                                                EdgeInsets.zero,
                                                                            minimumSize:
                                                                                const Size(32, 36),
                                                                            maximumSize:
                                                                                const Size(32, 36),
                                                                            tapTargetSize:
                                                                                MaterialTapTargetSize.shrinkWrap,
                                                                            side:
                                                                                BorderSide(
                                                                              color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
                                                                              width: 1,
                                                                            ),
                                                                            shape:
                                                                                RoundedRectangleBorder(
                                                                              borderRadius: BorderRadius.circular(8),
                                                                            ),
                                                                          ),
                                                                          child:
                                                                              Text(
                                                                            iconStr,
                                                                            style:
                                                                                TextStyle(
                                                                              fontSize: AppTypography.scaleFontSize(20),
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    );
                                                                  }).toList(),
                                                                ),
                                                              ),
                                                            Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .start,
                                                              children: [
                                                                if (_shouldShowLearnButton()) ...[
                                                                  SizedBox(
                                                                    height: 30,
                                                                    child:
                                                                        Opacity(
                                                                      opacity: isBeingProcessed
                                                                          ? 0.5
                                                                          : 1.0,
                                                                      child:
                                                                          OutlinedButton(
                                                                        onPressed: isBeingProcessed
                                                                            ? null
                                                                            : () =>
                                                                                widget.onLearn?.call(_item),
                                                                        style: OutlinedButton
                                                                            .styleFrom(
                                                                          padding: const EdgeInsets
                                                                              .symmetric(
                                                                              horizontal: 7),
                                                                          minimumSize: const Size(
                                                                              0,
                                                                              36),
                                                                          tapTargetSize:
                                                                              MaterialTapTargetSize.shrinkWrap,
                                                                          disabledForegroundColor: Theme.of(context)
                                                                              .colorScheme
                                                                              .onSurface
                                                                              .withValues(alpha: 0.38),
                                                                          side:
                                                                              BorderSide(
                                                                            color:
                                                                                Theme.of(context).colorScheme.outline.withValues(alpha: isBeingProcessed ? 0.15 : 0.3),
                                                                            width:
                                                                                1,
                                                                          ),
                                                                          shape:
                                                                              RoundedRectangleBorder(
                                                                            borderRadius:
                                                                                BorderRadius.circular(8),
                                                                          ),
                                                                        ),
                                                                        child:
                                                                            Row(
                                                                          mainAxisSize:
                                                                              MainAxisSize.min,
                                                                          children: [
                                                                            Icon(Icons.school,
                                                                                size: 18,
                                                                                color: isBeingProcessed ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38) : Theme.of(context).colorScheme.primary),
                                                                          ],
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                  if (_userId !=
                                                                          null &&
                                                                      (_item!.userId ==
                                                                              _userId ||
                                                                          widget
                                                                              .canEditCardsInTopic))
                                                                    const SizedBox(
                                                                        height:
                                                                            8),
                                                                ],
                                                                if (_userId !=
                                                                        null &&
                                                                    (_item!.userId ==
                                                                            _userId ||
                                                                        widget
                                                                            .canEditCardsInTopic))
                                                                  Wrap(
                                                                    spacing: 8,
                                                                    runSpacing:
                                                                        8,
                                                                    children: [
                                                                      SizedBox(
                                                                        height:
                                                                            30,
                                                                        child:
                                                                            Opacity(
                                                                          opacity: isBeingProcessed
                                                                              ? 0.5
                                                                              : 1.0,
                                                                          child:
                                                                              OutlinedButton(
                                                                            onPressed: isBeingProcessed
                                                                                ? null
                                                                                : () => widget.onEdit?.call(_item, () => _loadConcept()),
                                                                            style:
                                                                                OutlinedButton.styleFrom(
                                                                              padding: const EdgeInsets.symmetric(horizontal: 7),
                                                                              minimumSize: const Size(0, 36),
                                                                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                                              disabledForegroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                                                                              side: BorderSide(
                                                                                color: Theme.of(context).colorScheme.outline.withValues(alpha: isBeingProcessed ? 0.15 : 0.3),
                                                                                width: 1,
                                                                              ),
                                                                              shape: RoundedRectangleBorder(
                                                                                borderRadius: BorderRadius.circular(8),
                                                                              ),
                                                                            ),
                                                                            child:
                                                                                Row(
                                                                              mainAxisSize: MainAxisSize.min,
                                                                              children: [
                                                                                Icon(Icons.edit, size: 18, color: isBeingProcessed ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38) : Theme.of(context).colorScheme.onSurface),
                                                                              ],
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                      SizedBox(
                                                                        height:
                                                                            30,
                                                                        child:
                                                                            Opacity(
                                                                          opacity: isBeingProcessed
                                                                              ? 0.5
                                                                              : 1.0,
                                                                          child:
                                                                              OutlinedButton(
                                                                            onPressed: isBeingProcessed
                                                                                ? null
                                                                                : () => widget.onDelete?.call(_item),
                                                                            style:
                                                                                OutlinedButton.styleFrom(
                                                                              padding: const EdgeInsets.symmetric(horizontal: 7),
                                                                              minimumSize: const Size(0, 36),
                                                                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                                              disabledForegroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                                                                              side: BorderSide(
                                                                                color: Theme.of(context).colorScheme.outline.withValues(alpha: isBeingProcessed ? 0.15 : 0.3),
                                                                                width: 1,
                                                                              ),
                                                                              shape: RoundedRectangleBorder(
                                                                                borderRadius: BorderRadius.circular(8),
                                                                              ),
                                                                            ),
                                                                            child:
                                                                                Row(
                                                                              mainAxisSize: MainAxisSize.min,
                                                                              children: [
                                                                                Icon(Icons.delete, size: 18, color: isBeingProcessed ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38) : Theme.of(context).colorScheme.error),
                                                                              ],
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    ],
                                                                  ),
                                                              ],
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 2),
                                                  // Concept id, phrase and bin info below the image
                                                  _ConceptIdAndPhrase(
                                                    item: _item!,
                                                    binLines: () {
                                                      final t =
                                                          _buildLemmaInfoTooltip();
                                                      if (t.isEmpty)
                                                        return null;
                                                      return [t];
                                                    }(),
                                                  ),
                                                ],
                                              );
                                  },
                                ),
                              ),
                              // Content - show progressively as data loads
                              if (_shouldShowContent()) ...[
                                const SizedBox(height: 12),
                                if (_isLoadingLemmas && _item == null)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 16.0),
                                    child: Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                else if (_item != null)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16.0),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: _buildLanguageSections(context),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
        );
      },
    );
  }

  List<Widget> _buildLanguageSections(BuildContext context) {
    if (_item == null) return [];

    final languageVisibility = _getLanguageVisibility();
    final languagesToShow = _getLanguagesToShow();

    // Build sections for all visible languages in order
    // Show placeholders for missing cards
    final widgets = <Widget>[];

    // If languagesToShow is empty, fall back to unique languages from the item's cards (preserve order, no duplicates)
    final rawLangCodes = _item!.cards.map((c) => c.languageCode).toList();
    final seenLang = <String>{};
    final languagesToDisplay = languagesToShow.isNotEmpty
        ? languagesToShow
        : rawLangCodes.where((lang) => seenLang.add(lang)).toList();

    for (int i = 0; i < languagesToDisplay.length; i++) {
      final languageCode = languagesToDisplay[i];

      // Skip if language is not visible (only check if languageVisibility is not empty)
      if (languageVisibility.isNotEmpty &&
          languageVisibility[languageCode] != true) {
        continue;
      }

      if (i > 0) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12.0),
            child: Divider(
              height: 1,
              thickness: 1,
              color:
                  Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
            ),
          ),
        );
      }

      // Check if lemma exists for this language
      final card = _item!.getCardByLanguage(languageCode);

      if (card != null) {
        // Show lemma normally
        widgets.add(
          _buildLanguageSection(
            context,
            card: card,
            languageCode: languageCode,
          ),
        );
      } else {
        // Show slidable placeholder for missing lemma (sound button disabled)
        final placeholderCard = DictionaryCard(
          id: 0,
          conceptId: _item!.conceptId,
          languageCode: languageCode,
          translation: '',
        );
        widgets.add(
          _buildLanguageSection(
            context,
            card: placeholderCard,
            languageCode: languageCode,
          ),
        );
      }
    }

    return widgets;
  }

  Widget _buildLanguageSection(
    BuildContext context, {
    required DictionaryCard card,
    required String languageCode,
  }) {
    final isNative = widget.sourceLanguageCode != null &&
        languageCode.toLowerCase() == widget.sourceLanguageCode!.toLowerCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SlidableLemmaWidget(
          card: card,
          languageCode: languageCode,
          showDescription: !isNative,
          showExtraInfo: !isNative,
          showAudio: !isNative,
          onAudioUrlUpdated: (_) => _loadConcept(),
          enableSlidable: false,
          isOwner: _item != null &&
              _userId != null &&
              (_item!.userId == _userId || widget.canEditCardsInTopic),
          conceptId: _item?.conceptId,
          conceptTerm: _item?.conceptTerm,
          conceptDescription: _item?.conceptDescription,
          conceptAttribution: _item?.conceptAttribution,
          onLemmaUpdated: _loadConcept,
        ),
        // Notes
        if (card.notes != null && card.notes!.isNotEmpty && !_isEditing) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    HtmlEntityDecoder.decode(card.notes!),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontStyle: FontStyle.italic,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Runs lemma regeneration for all languages of the concept and collects audio,
/// similar to the create flow. Call after editing a concept; then close and
/// re-open the drawer to show updated content.
/// Uses all languages that have a lemma for this concept (not just visible ones).
Future<void> runPostEditRegenAndAudio(PairedDictionaryItem item) async {
  List<String> languageCodes;
  try {
    final allLemmas = await DictionaryService.instance.getLemmasOnly(
      item.conceptId,
      [], // empty = no filter, get all lemmas for the concept
      userId: item.userId,
      nativeLanguageCode: null,
    );
    final codes = <String>{};
    for (final lemma in allLemmas) {
      final code = (lemma as Map<String, dynamic>)['language_code'] as String?;
      if (code != null && code.isNotEmpty) {
        codes.add(code.toLowerCase());
      }
    }
    languageCodes = codes.toList();
  } catch (_) {
    languageCodes = item.cards.map((c) => c.languageCode).toList();
  }
  if (languageCodes.isEmpty) return;

  try {
    final lemmaResult = await FlashcardService.generateCardsForConcepts(
      conceptIds: [item.conceptId],
      languages: languageCodes,
    );
    final jobIds = lemmaResult['data']?['job_ids'] as List<dynamic>?;
    if (jobIds != null && jobIds.isNotEmpty) {
      await _pollForLemmaCompletionThenAudio(
        jobIds.cast<String>(),
        conceptId: item.conceptId,
      );
      await NotificationsService.ensureCardEdit(item.conceptId);
    } else if (lemmaResult['success'] == true) {
      await LemmaAudioService.generateAudioForConcept(item.conceptId);
      await NotificationsService.ensureCardEdit(item.conceptId);
    }
  } catch (_) {
    // Ignore; drawer will show existing data
  }
}

Future<void> _pollForLemmaCompletionThenAudio(
  List<String> jobIds, {
  required int conceptId,
}) async {
  const pollInterval = Duration(milliseconds: 500);
  const maxAttempts = 240;

  int attempt = 0;
  while (attempt < maxAttempts) {
    await Future.delayed(pollInterval);
    attempt++;
    try {
      final statusData = await ApiClient().post(
        '/lemmas/status-batch',
        body: {'job_ids': jobIds},
      ) as Map<String, dynamic>;
      final jobs = statusData['jobs'] as List<dynamic>? ?? [];
      int completed = 0;
      int failed = 0;
      for (final job in jobs) {
        final status = (job as Map<String, dynamic>)['status'] as String?;
        if (status == 'completed')
          completed++;
        else if (status == 'failed') failed++;
      }
      if (completed + failed == jobIds.length) {
        if (failed == 0) {
          unawaited(LemmaAudioService.generateAudioForConcept(conceptId));
        }
        return;
      }
    } on ApiException {
      // continue polling
    } catch (_) {
      // continue polling
    }
  }
}

/// Helper function to show a concept drawer from anywhere in the app.
///
/// Example usage:
/// ```dart
/// showConceptDrawer(
///   context,
///   conceptId: 123,
///   languageVisibility: {'en': true, 'es': true},
///   languagesToShow: ['en', 'es'],
/// );
/// ```
void showConceptDrawer(
  BuildContext context, {
  required int conceptId,
  Map<String, bool>? languageVisibility,
  List<String>? languagesToShow,
  String? targetLanguageCode,
  String? sourceLanguageCode,
  void Function(PairedDictionaryItem?, void Function()? onEditDoneWithoutRegen)?
      onEdit,
  void Function(PairedDictionaryItem?)? onDelete,
  void Function(PairedDictionaryItem?)? onLearn,
  VoidCallback? onItemUpdated,
  int? userId,
  bool canEditCardsInTopic = false,
  int? refetchLemmasAfterMs,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => ConceptDrawer(
        conceptId: conceptId,
        languageVisibility: languageVisibility,
        languagesToShow: languagesToShow,
        targetLanguageCode: targetLanguageCode,
        sourceLanguageCode: sourceLanguageCode,
        onEdit: onEdit,
        onDelete: onDelete,
        onLearn: onLearn,
        onItemUpdated: onItemUpdated,
        userId: userId,
        canEditCardsInTopic: canEditCardsInTopic,
        refetchLemmasAfterMs: refetchLemmasAfterMs,
        scrollController: scrollController,
      ),
    ),
  );
}
