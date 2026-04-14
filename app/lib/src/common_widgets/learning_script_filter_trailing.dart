import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Script chip row for filter sheet trailing content (Learn + Dictionary).
/// Mutates [selectedCodes] in place; parent reads on apply.
class LearningScriptFilterTrailing extends StatelessWidget {
  final List<Map<String, dynamic>> scriptOptions;
  final Set<String> allScriptCodes;
  final Set<String> selectedCodes;

  const LearningScriptFilterTrailing({
    super.key,
    required this.scriptOptions,
    required this.allScriptCodes,
    required this.selectedCodes,
  });

  @override
  Widget build(BuildContext context) {
    return StatefulBuilder(
      builder: (context, setInnerState) {
        Widget buildScriptChip({
          required String label,
          required bool isSelected,
          required VoidCallback onTap,
        }) {
          return GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? Theme.of(context).colorScheme.primaryContainer
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context)
                          .colorScheme
                          .outline
                          .withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected
                      ? Theme.of(context).colorScheme.onPrimaryContainer
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          );
        }

        Widget buildAllToggle({
          required bool allSelected,
          required VoidCallback onTap,
        }) {
          return GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color:
                      Theme.of(context).colorScheme.outline.withValues(alpha: 0),
                  width: 1,
                  style: BorderStyle.solid,
                ),
              ),
              child: Text(
                allSelected
                    ? AppLocalizations.of(context)!.filterAllOff
                    : AppLocalizations.of(context)!.filterAllOn,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.5),
                      fontSize: 12,
                    ),
              ),
            ),
          );
        }

        final allScriptsSelected =
            selectedCodes.length == allScriptCodes.length &&
                selectedCodes.containsAll(allScriptCodes);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RotatedBox(
                  quarterTurns: -1,
                  child: Text(
                    'SCRIPTS',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.6),
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: scriptOptions.map((row) {
                      final code =
                          (row['script_code'] as String? ?? '').toLowerCase();
                      final name = (row['script_name'] as String? ?? code).trim();
                      final isSelected = selectedCodes.contains(code);
                      return buildScriptChip(
                        label: name,
                        isSelected: isSelected,
                        onTap: () {
                          setInnerState(() {
                            if (!isSelected) {
                              selectedCodes.add(code);
                            } else if (selectedCodes.length > 1) {
                              selectedCodes.remove(code);
                            }
                          });
                        },
                      );
                    }).toList()
                      ..add(
                        buildAllToggle(
                          allSelected: allScriptsSelected,
                          onTap: () {
                            setInnerState(() {
                              if (allScriptsSelected) {
                                selectedCodes.clear();
                              } else {
                                selectedCodes
                                  ..clear()
                                  ..addAll(allScriptCodes);
                              }
                            });
                          },
                        ),
                      ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        );
      },
    );
  }
}
