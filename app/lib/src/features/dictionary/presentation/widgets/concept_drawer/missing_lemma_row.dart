import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Placeholder row shown for a card whose lemma is not yet available in a
/// given language. When [showGenerateButton] is true and [onGeneratePressed]
/// is provided, exposes an inline generate trigger; otherwise renders a
/// muted "Lemma to be retrieved" hint.
class MissingLemmaRow extends StatelessWidget {
  static const String placeholderText = 'Lemma to be retrieved';
  static const String generateButtonText = 'Generate';

  final String languageCode;
  final bool centeredLayout;
  final bool showGenerateButton;
  final bool isGenerating;
  final VoidCallback? onGeneratePressed;

  const MissingLemmaRow({
    super.key,
    required this.languageCode,
    this.centeredLayout = false,
    this.showGenerateButton = false,
    this.isGenerating = false,
    this.onGeneratePressed,
  });

  TextStyle? _placeholderStyle(BuildContext context) {
    return Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w400,
          fontStyle: FontStyle.italic,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        );
  }

  @override
  Widget build(BuildContext context) {
    final showButton = showGenerateButton && onGeneratePressed != null;
    final theme = Theme.of(context);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        LanguageFlagWidget(
          languageCode: languageCode,
          size: 18,
        ),
        const SizedBox(width: 8),
        if (!showButton)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: isGenerating
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        AppLocalizations.of(context)!
                            .dictionaryGeneratingLemmas,
                        style: _placeholderStyle(context),
                        textAlign:
                            centeredLayout ? TextAlign.center : TextAlign.start,
                      ),
                    ],
                  )
                : Text(
                    placeholderText,
                    style: _placeholderStyle(context),
                    textAlign:
                        centeredLayout ? TextAlign.center : TextAlign.start,
                  ),
          ),
        if (showButton)
          Flexible(
            child: OutlinedButton.icon(
              onPressed: isGenerating ? null : onGeneratePressed,
              icon: isGenerating
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: theme.colorScheme.primary,
                      ),
                    )
                  : Icon(
                      Icons.auto_awesome_rounded,
                      size: 15,
                      color: theme.colorScheme.primary,
                    ),
              label: Text(
                generateButtonText,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.primary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                side: BorderSide(
                  color: theme.colorScheme.primary.withValues(alpha: 0.35),
                ),
                backgroundColor:
                    theme.colorScheme.primary.withValues(alpha: 0.06),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
              ),
            ),
          ),
      ],
    );
    if (centeredLayout) {
      return Align(
        alignment: Alignment.center,
        child: row,
      );
    }
    return row;
  }
}
