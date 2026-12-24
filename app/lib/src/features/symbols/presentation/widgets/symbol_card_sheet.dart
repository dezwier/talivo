import 'package:flutter/material.dart';

import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_exercise_frame.dart';

/// A symbol to look at, in a sheet: the symbol large, its sound (said as the sheet opens) and
/// its example word.
Future<void> showSymbolCardSheet(BuildContext context, SymbolCard card, {required String? learningLanguage}) {
  SymbolAudioService.instance.play(card, learningLanguage: learningLanguage ?? '');
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      final example = card.example;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(card.symbol, style: TextStyle(fontSize: 112, height: 1.15, color: scheme.onSurface)),
              Text(
                card.sound,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              SymbolSoundButton(card: card, learningLanguage: learningLanguage, size: 52),
              if (example != null) ...[
                const SizedBox(height: 16),
                Text(example.text, style: theme.textTheme.headlineMedium),
                if (example.romanization.isNotEmpty)
                  Text(
                    example.romanization,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                if (example.meaning != null) Text(example.meaning!, style: theme.textTheme.bodyLarge),
              ],
            ],
          ),
        ),
      );
    },
  );
}
