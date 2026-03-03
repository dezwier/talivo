import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'image_selector_widget.dart';

/// Form card for create concept: image selector, topic chips, caption, advanced options,
/// and when [isWide] also create button and languages message.
class CreateConceptFormCard extends StatelessWidget {
  final CreateConceptController controller;
  final TextEditingController termController;
  final TextEditingController descriptionController;
  final TextEditingController attributionController;
  final FocusNode termFocusNode;
  final GlobalKey imageKey;
  final GlobalKey topicsKey;
  final GlobalKey captionKey;
  final GlobalKey createButtonKey;
  final bool isWide;
  final VoidCallback onCreate;
  final VoidCallback onAddTopicPressed;

  static const double _topicButtonSize = 30;
  static const double _topicButtonGap = 8;
  static const int _topicButtonsPerRow = 4;
  static const double _widePlaceholderSize = 450;
  static const int _maxCaption = 400;
  static const int _maxDescription = 500;
  static const int _maxAttribution = 200;

  const CreateConceptFormCard({
    super.key,
    required this.controller,
    required this.termController,
    required this.descriptionController,
    required this.attributionController,
    required this.termFocusNode,
    required this.imageKey,
    required this.topicsKey,
    required this.captionKey,
    required this.createButtonKey,
    required this.isWide,
    required this.onCreate,
    required this.onAddTopicPressed,
  });

  @override
  Widget build(BuildContext context) {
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

    if (isWide) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 0.0),
        decoration: decoration,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RepaintBoundary(
                key: imageKey,
                child: SizedBox(
                  width: _widePlaceholderSize,
                  height: _widePlaceholderSize,
                  child: controller.isLoggedIn
                      ? ImageSelectorWidget(
                          initialImage: controller.selectedImage,
                          onImageChanged: (image) =>
                              controller.setSelectedImage(image),
                        )
                      : _buildLoggedOutImagePreview(context),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RepaintBoundary(
                      key: topicsKey,
                      child: _buildTopicButtons(context, singleRow: true),
                    ),
                    const SizedBox(height: 12),
                    RepaintBoundary(
                      key: captionKey,
                      child: _buildCaptionField(context),
                    ),
                    const SizedBox(height: 8),
                    _buildAdvancedOptions(context),
                    const SizedBox(height: 16),
                    _buildCreateButton(context, compact: true),
                    _buildLanguagesMessage(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 0.0),
      decoration: decoration,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: RepaintBoundary(
                    key: imageKey,
                    child: controller.isLoggedIn
                        ? ImageSelectorWidget(
                            initialImage: controller.selectedImage,
                            onImageChanged: (image) =>
                                controller.setSelectedImage(image),
                          )
                        : AspectRatio(
                            aspectRatio: 1,
                            child: _buildLoggedOutImagePreview(context),
                          ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: RepaintBoundary(
                    key: topicsKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [_buildTopicButtons(context)],
                    ),
                  ),
                ),
              ],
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

  Widget _buildLoggedOutCaptionField(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InputDecorator(
      decoration: InputDecoration(
        labelText: l10n.createCaptionLabel,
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
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      child: Text(
        l10n.createLoggedOutCaptionPlaceholder,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
            ),
      ),
    );
  }

  Widget _buildTopicButtons(BuildContext context, {bool singleRow = false}) {
    if (controller.isLoadingTopics) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        ),
      );
    }
    final topics = controller.topics;
    final topicWidgets = <Widget>[
      for (final topic in topics) _buildTopicButton(context, topic),
      _buildAddTopicButton(context),
    ];
    if (singleRow) {
      return Wrap(
        spacing: _topicButtonGap,
        runSpacing: _topicButtonGap,
        children: topicWidgets,
      );
    }
    final rows = <Widget>[];
    for (var i = 0; i < topicWidgets.length; i += _topicButtonsPerRow) {
      final rowChildren =
          topicWidgets.skip(i).take(_topicButtonsPerRow).toList();
      rows.add(
        Padding(
          padding: EdgeInsets.only(
            bottom: i + _topicButtonsPerRow < topicWidgets.length
                ? _topicButtonGap
                : 0,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var j = 0; j < rowChildren.length; j++) ...[
                if (j > 0) const SizedBox(width: _topicButtonGap),
                rowChildren[j],
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows,
    );
  }

  Widget _buildAddTopicButton(BuildContext context) {
    return SizedBox(
      width: _topicButtonSize,
      height: _topicButtonSize,
      child: OutlinedButton(
        onPressed: controller.isLoggedIn ? onAddTopicPressed : null,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(_topicButtonSize, _topicButtonSize),
          side: BorderSide(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
          backgroundColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        child: Icon(
          Icons.add,
          size: AppTypography.scaleFontSize(20),
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
        ),
      ),
    );
  }

  Widget _buildTopicButton(BuildContext context, Topic topic) {
    final isSelected =
        controller.selectedTopics.any((t) => t.id == topic.id);
    return SizedBox(
      width: _topicButtonSize,
      height: _topicButtonSize,
      child: OutlinedButton(
        onPressed: () => controller.setSelectedTopic(topic),
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(_topicButtonSize, _topicButtonSize),
          side: BorderSide(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
          backgroundColor: isSelected
              ? Theme.of(context).colorScheme.primaryContainer
              : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        child: Text(
          topic.icon != null && topic.icon!.isNotEmpty ? topic.icon! : '📁',
          style: TextStyle(
              fontSize: AppTypography.scaleFontSize(20), height: 1.0),
        ),
      ),
    );
  }

  Widget _buildCaptionField(BuildContext context) {
    if (!controller.isLoggedIn) {
      return _buildLoggedOutCaptionField(context);
    }
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: termController,
      builder: (context, value, _) {
        final len = value.text.length;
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
            labelText: AppLocalizations.of(context)!.createCaptionLabel,
            hintText: AppLocalizations.of(context)!.createCaptionHint,
            counterText: len >= _maxCaption ? '$len / $_maxCaption' : '',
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
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          minLines: 1,
          maxLines: 8,
          validator: (value) {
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
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        dense: true,
        minTileHeight: 0,
        controlAffinity: ListTileControlAffinity.leading,
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        title: Text(
          AppLocalizations.of(context)!.createAdvancedLabel,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.6),
              ),
        ),
        children: [
          const SizedBox(height: 4),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: descriptionController,
            builder: (context, value, _) {
              final len = value.text.length;
              return TextFormField(
                controller: descriptionController,
                enabled: controller.isLoggedIn,
                textCapitalization: TextCapitalization.sentences,
                maxLength: _maxDescription,
                decoration: InputDecoration(
                  labelText:
                      AppLocalizations.of(context)!.createDescriptionLabel,
                  hintText: AppLocalizations.of(context)!.createDescriptionHint,
                  counterText: len >= _maxDescription
                      ? '$len / $_maxDescription'
                      : '',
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
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                minLines: 1,
                maxLines: 3,
              );
            },
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: attributionController,
            builder: (context, value, _) {
              final len = value.text.length;
              return TextFormField(
                controller: attributionController,
                enabled: controller.isLoggedIn,
                textCapitalization: TextCapitalization.sentences,
                maxLength: _maxAttribution,
                decoration: InputDecoration(
                  labelText:
                      AppLocalizations.of(context)!.createAttributionLabel,
                  hintText: AppLocalizations.of(context)!.createAttributionHint,
                  counterText: len >= _maxAttribution
                      ? '$len / $_maxAttribution'
                      : '',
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
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                minLines: 1,
                maxLines: 2,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCreateButton(BuildContext context, {bool compact = false}) {
    const buttonHeight = 48.0;
    return RepaintBoundary(
      key: createButtonKey,
      child: SizedBox(
        width: compact ? null : double.infinity,
        height: buttonHeight,
        child: ElevatedButton(
          onPressed: (controller.isCreatingConcept || !controller.isLoggedIn)
              ? null
              : onCreate,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, buttonHeight),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 16 : 24,
              vertical: 0,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: controller.isCreatingConcept
              ? SizedBox(
                  height: compact ? 16 : 20,
                  width: compact ? 16 : 20,
                  child: const CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Text(
                  compact
                      ? AppLocalizations.of(context)!.createConceptButton
                      : AppLocalizations.of(context)!.createCardButton,
                  style: TextStyle(
                    fontSize: AppTypography.scaleFontSize(compact ? 14 : 16),
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildLanguagesMessage(BuildContext context) {
    final user = controller.currentUser;
    if (user == null || controller.selectedLanguages.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
    );
    final prefix = l10n.createCardCreatedInPrefix;
    final suffix = l10n.createCardCreatedInSuffix;
    final codes = controller.selectedLanguages;
    final children = <Widget>[
      Text(prefix, style: style),
    ];
    for (var i = 0; i < codes.length; i++) {
      final code = codes.elementAt(i);
      final name = _languageDisplayName(code);
      final isLast = i == codes.length - 1;
      children.add(LanguageFlagWidget(languageCode: code, size: 14));
      children.add(const SizedBox(width: 4));
      children.add(Text(isLast ? '$name.' : name, style: style));
      if (!isLast) {
        children.add(Text(' ${l10n.createCardCreatedInConnector} ', style: style));
      }
    }
    children.add(Text(suffix, style: style));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: Theme.of(context)
                .colorScheme
                .onSurface
                .withValues(alpha: 0.5),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  String _languageDisplayName(String code) {
    for (final lang in controller.languages) {
      if (lang.code == code) return lang.name;
    }
    return code;
  }
}
