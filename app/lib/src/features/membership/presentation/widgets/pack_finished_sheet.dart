import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The message to a free learner who finished a free pack: well done, what stays free, and
/// Premium for what comes next. True when they want to see Premium.
Future<bool> showPackFinishedSheet(
  BuildContext context, {
  required String finished,
  required String next,
  required bool theory,
}) async {
  final wanted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => PackFinishedSheet(finished: finished, next: next, theory: theory),
  );
  return wanted ?? false;
}

class PackFinishedSheet extends StatelessWidget {
  const PackFinishedSheet({super.key, required this.finished, required this.next, required this.theory});

  /// The finished pack (`A1.1`) or Course level (`A1`), and the one after it.
  final String finished;
  final String next;

  /// A level of the Course, not a vocab pack.
  final bool theory;

  static const unlockKey = 'pack-finished-unlock';
  static const laterKey = 'pack-finished-later';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? AppColors.darkBackground : AppColors.lightBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetHandle()),
              const SizedBox(height: 20),
              const Icon(Icons.emoji_events_rounded, size: 64, color: LeitnerBinChrome.masteredGold),
              const SizedBox(height: 12),
              Text(
                l10n.packFinishedTitle(finished),
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(
                theory ? l10n.packFinishedTheoryBody(finished, next) : l10n.packFinishedVocabBody(finished, next),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.45),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const ValueKey<String>(unlockKey),
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.workspace_premium, size: 20),
                label: Text(l10n.premiumUnlock(next)),
              ),
              TextButton(
                key: const ValueKey<String>(laterKey),
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.packFinishedLater),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
