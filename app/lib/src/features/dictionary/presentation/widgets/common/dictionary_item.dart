import 'dart:math' as math;
import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:lfd_ui/lfd_ui.dart' show CardSlab;
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/constants/script_font_scales.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item_overview_info.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_back_grammar_section.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_collector_image.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_card_notes.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_card_glow.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_bottom_fade.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_centered_metadata.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_image_action_overlay.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_placeholders.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_tutorial.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_types.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item_asymmetric_aspect.dart';

export 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_types.dart';

part 'dictionary_item_state.dart';
part 'dictionary_item_state_flip.dart';
part 'dictionary_item_state_asymmetric.dart';
part 'dictionary_item_state_actions.dart';
part 'dictionary_item_state_grammar.dart';
part 'dictionary_item_face_extension.dart';
part 'dictionary_item_face_sections.dart';
part 'dictionary_item_face_language_section.dart';
part 'dictionary_item_face_explanation_bilingual.dart';
part 'dictionary_item_face_language_eval.dart';
part 'dictionary_item_face_language.dart';

String? _parsedScriptLabelFromHint(String? hint) {
  if (hint == null) return null;
  final t = hint.trim();
  final m = RegExp(r'^script:\s*(.+)$', caseSensitive: false).firstMatch(t);
  return m?.group(1)?.trim();
}

class DictionaryItemWidget extends StatefulWidget {
  final PairedDictionaryItem item;
  final String? sourceLanguageCode;
  final String? targetLanguageCode;

  /// When non-null, restricts which script lines show for [targetLanguageCode] lemmas only.
  final List<String>? enabledLearningScriptCodes;
  final Set<String> languagesWithGender;
  final Set<String> languagesWithMultipleArticles;
  final Map<String, bool> languageVisibility;
  final List<String> languagesToShow;
  final bool showDescription;
  final bool showExampleSentence;
  final bool showExtraInfo;
  final bool showIpa;
  final bool showImage;
  final bool showConceptInfo;
  final bool showActionButtons;
  final bool showTopicIconsInCenteredMetadata;
  final List<PairedDictionaryItem> allItems;
  final VoidCallback? onTap;
  final ValueChanged<Map<String, dynamic>>? onTopicTap;

  /// When true, long-press opens edit + learn actions (buttons may be disabled).
  final bool showLongPressActions;
  final bool editEnabled;
  final String editDisabledMessage;
  final VoidCallback onEditPressed;
  final bool learnEnabled;
  final String learnDisabledMessage;
  final VoidCallback onLearnPressed;
  final Future<String?> Function()? onLearnBlockedMessage;
  final bool reportEnabled;
  final String reportDisabledMessage;
  final VoidCallback onReportPressed;
  final VoidCallback? onDelete;
  final Function(PairedDictionaryItem)? onItemUpdated;
  final Future<void> Function(int conceptId, String languageCode)?
      onGenerateMissingLemma;
  final int? currentUserId; // Current logged-in user ID
  final GlobalKey? tutorialCardKey;
  final GlobalKey? tutorialConceptInfoKey;
  final GlobalKey? tutorialLemmasKey;

  /// When true, the face whose mode is [DictionaryFacePresentationMode.immersion] gets one-shot lemma audio autoplay.
  final bool autoPlayImmersionFaceAudio;

  /// Fires whenever an inline `LemmaAudioPlayer` finishes generating audio for a card.
  /// Receives the card's lemma id and the new audio URL/path. Use to backfill
  /// `audio_path` in lesson state so subsequent exercises can skip generation.
  final void Function(int lemmaId, String audioUrl)? onLemmaAudioUrlUpdated;

  final DictionaryItemEvaluationData? evaluationData;

  /// Scroll + off-screen measure layout used by dictionary hub and lesson cards.
  final bool useHubScrollableFaces;

  /// When true with [useHubScrollableFaces], flip height changes animate. When false
  /// (topic drawer), height still snaps to the front but without [AnimatedSize].
  final bool hubSnapCardHeight;

  /// Lesson exercises: after input, keep the latched hub display height fixed so
  /// evaluation chrome does not resize the card shell.
  final bool freezeHubDisplayHeight;

  /// How each physical face presents (immersion / explanation / reproduction).
  final DictionaryFlashcardFacePair flashcardFacePair;
  final bool enableHorizontalFlipDrag;
  final DictionaryItemLemmaTitleOverrideBuilder?
      frontLearningTitleOverrideBuilder;
  final bool compactInputDescriptionSpacing;
  final double? inputDescriptionTopSpacingOverride;
  final bool dismissKeyboardOnInteraction;
  final bool reproductionShowDescriptionForAllEntries;
  final bool prelayoutHiddenSizingFaces;

  /// When non-null, replaces default outer padding around the flip shell.
  final EdgeInsets? cardOuterPaddingOverride;

  /// Fires when the Y-axis flip crosses between physical front and back (edges only).
  ///
  /// Prefer this over polling flip angle; paired with [dismissKeyboardOnInteraction]
  /// the widget dismisses the IME once when the back face becomes visible.
  final ValueChanged<bool>? onPhysicalBackFaceVisibleChanged;

  /// After generating or refetching grammar breakdown, refresh this concept from the server.
  final Future<void> Function(int conceptId)? onRefreshConcept;

  /// True while lemmas are being generated after create or edit.
  final bool isLemmaGenerationInProgress;

  /// True while the item comes from a cached page the server has not confirmed.
  final bool isFromCache;

  const DictionaryItemWidget({
    super.key,
    required this.item,
    this.sourceLanguageCode,
    this.targetLanguageCode,
    this.enabledLearningScriptCodes,
    this.languagesWithGender = const {},
    this.languagesWithMultipleArticles = const {},
    required this.languageVisibility,
    required this.languagesToShow,
    this.showDescription = true,
    this.showExampleSentence = true,
    this.showExtraInfo = true,
    this.showIpa = true,
    this.showImage = true,
    this.showConceptInfo = true,
    this.showActionButtons = true,
    this.showTopicIconsInCenteredMetadata = false,
    required this.allItems,
    this.onTap,
    this.onTopicTap,
    this.showLongPressActions = false,
    this.editEnabled = false,
    this.editDisabledMessage = '',
    required this.onEditPressed,
    this.learnEnabled = false,
    this.learnDisabledMessage = '',
    required this.onLearnPressed,
    this.onLearnBlockedMessage,
    this.reportEnabled = false,
    this.reportDisabledMessage = '',
    required this.onReportPressed,
    this.onDelete,
    this.onItemUpdated,
    this.onGenerateMissingLemma,
    this.currentUserId,
    this.tutorialCardKey,
    this.tutorialConceptInfoKey,
    this.tutorialLemmasKey,
    this.autoPlayImmersionFaceAudio = false,
    this.onLemmaAudioUrlUpdated,
    this.evaluationData,
    this.useHubScrollableFaces = false,
    this.hubSnapCardHeight = true,
    this.freezeHubDisplayHeight = false,
    this.flashcardFacePair = DictionaryFlashcardFacePair.learning,
    this.enableHorizontalFlipDrag = true,
    this.frontLearningTitleOverrideBuilder,
    this.compactInputDescriptionSpacing = false,
    this.inputDescriptionTopSpacingOverride,
    this.dismissKeyboardOnInteraction = false,
    this.reproductionShowDescriptionForAllEntries = false,
    this.prelayoutHiddenSizingFaces = true,
    this.cardOuterPaddingOverride,
    this.onPhysicalBackFaceVisibleChanged,
    this.onRefreshConcept,
    this.isLemmaGenerationInProgress = false,
    this.isFromCache = false,
  });

  @override
  State<DictionaryItemWidget> createState() => _DictionaryItemWidgetState();
}
