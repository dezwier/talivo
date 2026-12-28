import 'package:flutter/material.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/common_widgets/form_field_info_icon.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/create/presentation/widgets/image_selector_widget.dart';

/// Selection card for multi-card create: image picker, caption, advanced options only.
/// No topic chips, no create button.
class CreateSelectionCard extends StatelessWidget {
  final int slotIndex;
  final CreateConceptController controller;
  final TextEditingController termController;
  final TextEditingController descriptionController;
  final TextEditingController attributionController;
  final FocusNode termFocusNode;
  final GlobalKey? imageKey;
  final GlobalKey? captionKey;
  /// When true, caption is optional (used in multi-card flow where at least one card must have caption).
  final bool skipCaptionValidation;
  /// When true, show a remove (-) button for this card.
  final bool canRemove;
  /// Called when the user taps the remove button (only when [canRemove] is true).
  final VoidCallback? onRemove;
  /// Called after multiple images were selected and slots were inserted (e.g. to scroll carousel).
  final VoidCallback? onSlotsInserted;
  /// Called when user taps to add images but already at slot limit (e.g. open membership drawer for free users).
  final VoidCallback? onAtImageLimitTap;
  /// Called when the user taps the generate-caption icon in the caption field (slot index passed).
  final void Function(int slotIndex)? onGenerateCaptionTap;
  /// Called when the user taps the generate-image icon in the caption field (slot index passed).
  final void Function(int slotIndex)? onGenerateImageTap;
  /// When true, show loading spinner for this card's caption (only this slot is being generated).
  final bool isGeneratingCaptionForThisSlot;
  /// When true, show loading spinner for this card's image (only this slot is being generated).
  final bool isGeneratingImageForThisSlot;

  static const int _maxCaption = 400;
  static const double _imageSize = 210;

  const CreateSelectionCard({
    super.key,
    required this.slotIndex,
    required this.controller,
    required this.termController,
    required this.descriptionController,
    required this.attributionController,
    required this.termFocusNode,
    this.imageKey,
    this.captionKey,
    this.skipCaptionValidation = false,
    this.canRemove = false,
    this.onRemove,
    this.onSlotsInserted,
    this.onAtImageLimitTap,
    this.onGenerateCaptionTap,
    this.onGenerateImageTap,
    this.isGeneratingCaptionForThisSlot = false,
    this.isGeneratingImageForThisSlot = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasCaption = termController.text.trim().isNotEmpty;
    final hasImage = controller.getSlotImage(slotIndex) != null;
    final showGenerateImageInPlaceholder = onGenerateImageTap != null &&
        !hasImage &&
        hasCaption;
    final decoration = BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
        width: 1.0,
        style: BorderStyle.solid,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    );

    return Container(
      decoration: decoration,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: 16.0, vertical: 16.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RepaintBoundary(
                  key: imageKey,
                  child: SizedBox(
                    width: _imageSize,
                    height: _imageSize,
                    child: controller.isLoggedIn
                        ? ImageSelectorWidget(
                            initialImage:
                                controller.getSlotImage(slotIndex),
                            onImageChanged: (image) =>
                                controller.setSlotImage(slotIndex, image),
                            allowMultiple: true,
                            onImagesChanged: (list) {
                              if (list.isEmpty) return;
                              final emptyIndices =
                                  controller.emptySlotIndices;
                              final emptyCount = emptyIndices.length;
                              final canAddSlots =
                                  controller.maxSlotsForCreate -
                                      controller.slotCount;
                              final maxTotal = emptyCount + canAddSlots;
                              final capped = list.length > maxTotal
                                  ? list.take(maxTotal).toList()
                                  : list;
                              if (capped.isEmpty) return;
                              final toFill = capped.length < emptyCount
                                  ? capped.length
                                  : emptyCount;
                              for (var i = 0; i < toFill; i++) {
                                controller.setSlotImage(
                                    emptyIndices[i], capped[i]);
                              }
                              if (capped.length > emptyCount) {
                                final overflow =
                                    capped.sublist(emptyCount);
                                controller.appendSlots(overflow);
                                onSlotsInserted?.call();
                              }
                            },
                            maxAdditionalImages: (controller
                                    .emptySlotIndices.length +
                                (controller.maxSlotsForCreate -
                                    controller.slotCount))
                                .clamp(0, 20),
                            onAtLimitTap: onAtImageLimitTap,
                            onGenerateFromCaptionTap: showGenerateImageInPlaceholder
                                ? () => onGenerateImageTap?.call(slotIndex)
                                : null,
                            showGenerateFromCaption:
                                showGenerateImageInPlaceholder,
                            isGeneratingFromCaption: isGeneratingImageForThisSlot,
                          )
                        : _buildLoggedOutImagePreview(context),
                  ),
                ),
                const SizedBox(height: 16),
                RepaintBoundary(
                  key: captionKey,
                  child: _buildCaptionField(context),
                ),
                const SizedBox(height: 8),
                _buildAdvancedOptions(context),
              ],
            ),
          ),
          if (canRemove && onRemove != null)
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onRemove,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '#${slotIndex + 1}',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w400,
                              ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.remove,
                          size: 20,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static const String _loggedOutImageAsset = 'assets/images/cards.png';

  Widget _buildLoggedOutImagePreview(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context)
              .colorScheme
              .outline
              .withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        _loggedOutImageAsset,
        fit: BoxFit.cover,
      ),
    );
  }

  /// The field asks for what this subject's cards are: a word, or a sentence.
  String _captionLabel(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return controller.kind == CardKind.sentences ? l10n.createCaptionLabelSentence : l10n.createCaptionLabelWord;
  }

  String _captionTooltip(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return controller.kind == CardKind.sentences ? l10n.createConceptTooltipSentence : l10n.createConceptTooltipWord;
  }

  Widget _buildCaptionField(BuildContext context) {
    if (!controller.isLoggedIn) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: _captionLabel(context),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: Theme.of(context).brightness == Brightness.light
                  ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                  : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: Theme.of(context).brightness == Brightness.light
                  ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                  : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
            ),
          ),
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          suffixIcon: FormFieldInfoIcon(
            message: _captionTooltip(context),
          ),
          suffixIconConstraints: FormFieldInfoIcon.kSuffixAlignConstraints,
        ),
        child: Text(
          AppLocalizations.of(context)!.createLoggedOutCaptionPlaceholder,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.6),
              ),
        ),
      );
    }
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: termController,
      builder: (context, value, _) {
        final len = value.text.length;
        final hasCaption = value.text.trim().isNotEmpty;
        final hasImage = controller.getSlotImage(slotIndex) != null;
        final showGenerateButton = onGenerateCaptionTap != null &&
            hasImage &&
            !hasCaption;
        final showSuffix = showGenerateButton || isGeneratingCaptionForThisSlot;
        return TextFormField(
          controller: termController,
          focusNode: termFocusNode,
          autofocus: false,
          enabled: true,
          textCapitalization: TextCapitalization.sentences,
          maxLength: _maxCaption,
          onTap: () {
            termFocusNode.canRequestFocus = true;
            termFocusNode.requestFocus();
          },
          decoration: InputDecoration(
            labelText: _captionLabel(context),
            hintText: AppLocalizations.of(context)!.createCaptionHint,
            counterText: len >= _maxCaption ? '$len / $_maxCaption' : '',
            isDense: true,
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (showSuffix)
                  SizedBox(
                    width: 32,
                    height: 40,
                    child: Center(
                      child: isGeneratingCaptionForThisSlot
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary,
                              ),
                            )
                          : Tooltip(
                              message: l10n.createGenerateCaptions,
                              child: Semantics(
                                label: l10n.createGenerateCaptions,
                                button: true,
                                child: IconButton(
                                  icon: Icon(
                                    Icons.auto_awesome,
                                    size: 18,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.8),
                                  ),
                                  onPressed: () =>
                                      onGenerateCaptionTap?.call(slotIndex),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 28,
                                    minHeight: 28,
                                  ),
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                FormFieldInfoIcon(message: _captionTooltip(context)),
              ],
            ),
            suffixIconConstraints: FormFieldInfoIcon.kSuffixAlignConstraints,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: Theme.of(context).brightness == Brightness.light
                    ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                    : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: Theme.of(context).brightness == Brightness.light
                    ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                    : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 2,
              ),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          minLines: 1,
          maxLines: 8,
          validator: skipCaptionValidation
              ? null
              : (value) {
                  if (value == null || value.trim().isEmpty) {
                    return AppLocalizations.of(context)!.createCaptionRequired;
                  }
                  return null;
                },
        );
      },
    );
  }

  Widget _buildAdvancedOptions(BuildContext context) {
    return _AdvancedOptionsExpansionTile(
      descriptionController: descriptionController,
      attributionController: attributionController,
      controller: controller,
    );
  }
}

class _AdvancedOptionsExpansionTile extends StatefulWidget {
  const _AdvancedOptionsExpansionTile({
    required this.descriptionController,
    required this.attributionController,
    required this.controller,
  });

  final TextEditingController descriptionController;
  final TextEditingController attributionController;
  final CreateConceptController controller;

  @override
  State<_AdvancedOptionsExpansionTile> createState() =>
      _AdvancedOptionsExpansionTileState();
}

class _AdvancedOptionsExpansionTileState extends State<_AdvancedOptionsExpansionTile>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  AnimationController? _expandController;
  Animation<double>? _expandAnimation;
  Animation<double>? _chevronRotation;

  static const int _maxDescription = 500;
  static const int _maxAttribution = 200;
  static const Duration _expandDuration = Duration(milliseconds: 200);

  void _ensureAnimations() {
    if (_expandController != null) return;
    final controller = AnimationController(
      duration: _expandDuration,
      vsync: this,
      value: _expanded ? 1.0 : 0.0,
    );
    final expandAnimation = CurvedAnimation(
      parent: controller,
      curve: Curves.easeInOutCubic,
    );
    _expandController = controller;
    _expandAnimation = expandAnimation;
    _chevronRotation =
        Tween<double>(begin: 0.0, end: 0.5).animate(expandAnimation);
  }

  @override
  void dispose() {
    _expandController?.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    _ensureAnimations();
    setState(() {
      _expanded = !_expanded;
      if (_expanded) {
        _expandController!.forward();
      } else {
        _expandController!.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _ensureAnimations();
    final labelStyle = Theme.of(context).textTheme.labelMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
        );
    final mutedIconColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _toggleExpanded,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppLocalizations.of(context)!.createAdvancedLabel,
                style: labelStyle,
              ),
              const SizedBox(width: 4),
              RotationTransition(
                turns: _chevronRotation!,
                child: Icon(
                  Icons.expand_more,
                  size: 20,
                  color: mutedIconColor,
                ),
              ),
            ],
          ),
        ),
        ClipRect(
          child: SizeTransition(
            sizeFactor: _expandAnimation!,
            axisAlignment: -1.0,
            child: FadeTransition(
              opacity: _expandAnimation!,
              child: _buildExpandedFields(context),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExpandedFields(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: widget.descriptionController,
          builder: (context, value, _) {
            final len = value.text.length;
            final l10n = AppLocalizations.of(context)!;
            return TextFormField(
              controller: widget.descriptionController,
              enabled: widget.controller.isLoggedIn,
              textCapitalization: TextCapitalization.sentences,
              maxLength: _maxDescription,
              decoration: InputDecoration(
                labelText: l10n.createDescriptionLabel,
                hintText: l10n.createDescriptionHint,
                hintMaxLines: 1,
                isDense: true,
                suffixIcon:
                    FormFieldInfoIcon(message: l10n.createContextTooltip),
                suffixIconConstraints:
                    FormFieldInfoIcon.kSuffixAlignConstraints,
                counterText:
                    len >= _maxDescription ? '$len / $_maxDescription' : '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: Theme.of(context).brightness == Brightness.light
                        ? Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.3)
                        : Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.5),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: Theme.of(context).brightness == Brightness.light
                        ? Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.3)
                        : Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.5),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  ),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              minLines: 1,
              maxLines: 8,
            );
          },
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: widget.attributionController,
          builder: (context, value, _) {
            final len = value.text.length;
            final l10n = AppLocalizations.of(context)!;
            return TextFormField(
              controller: widget.attributionController,
              enabled: widget.controller.isLoggedIn,
              textCapitalization: TextCapitalization.sentences,
              maxLength: _maxAttribution,
              decoration: InputDecoration(
                labelText: l10n.createAttributionLabel,
                hintText: l10n.createAttributionHint,
                hintMaxLines: 1,
                isDense: true,
                suffixIcon:
                    FormFieldInfoIcon(message: l10n.createSourceTooltip),
                suffixIconConstraints:
                    FormFieldInfoIcon.kSuffixAlignConstraints,
                counterText:
                    len >= _maxAttribution ? '$len / $_maxAttribution' : '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: Theme.of(context).brightness == Brightness.light
                        ? Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.3)
                        : Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.5),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: Theme.of(context).brightness == Brightness.light
                        ? Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.3)
                        : Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.5),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  ),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              minLines: 1,
              maxLines: 4,
            );
          },
        ),
      ],
    );
  }
}
