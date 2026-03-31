import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog_tab.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Bottom sheet hosting the grammar catalog (same stack as other drawers).
void showGrammarCatalogDrawer({
  required BuildContext context,
  required String? learningLanguageCode,
  required String? nativeLanguageCode,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (ctx) {
      return DraggableSheetWrapper(
        childBuilder: (scrollController) => _GrammarCatalogDrawerBody(
          scrollController: scrollController,
          learningLanguageCode: learningLanguageCode,
          nativeLanguageCode: nativeLanguageCode,
        ),
      );
    },
  );
}

class _GrammarCatalogDrawerBody extends StatefulWidget {
  const _GrammarCatalogDrawerBody({
    required this.scrollController,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
  });

  final ScrollController scrollController;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;

  @override
  State<_GrammarCatalogDrawerBody> createState() =>
      _GrammarCatalogDrawerBodyState();
}

class _GrammarCatalogDrawerBodyState extends State<_GrammarCatalogDrawerBody> {
  int _tutorialRunId = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SizedBox(
          height: constraints.maxHeight,
          child: Material(
            color: colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colorScheme.onSurface.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 14),
                  child: Row(
                    children: [
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          l10n.lemmaActionGrammarLabel,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.info_outline,
                          size: 22,
                          color: colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                        onPressed: () {
                          setState(() => _tutorialRunId++);
                        },
                        style: IconButton.styleFrom(
                          padding: const EdgeInsets.all(4),
                          minimumSize: const Size(36, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        tooltip: l10n.learnHowToUseGrammarCatalog,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: GrammarCatalogTab(
                    learningLanguageCode: widget.learningLanguageCode,
                    nativeLanguageCode: widget.nativeLanguageCode,
                    isCurrentTab: true,
                    tutorialRunId: _tutorialRunId,
                    embedInSheet: true,
                    sheetScrollController: widget.scrollController,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
