import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/presentation/controllers/reading_help_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// How the learned language's texts of a card are read in Latin letters, for the widgets under
/// it: a text (as shown, without backticks) -> its reading. [on] says whether they show.
class ReadingHelp extends InheritedWidget {
  const ReadingHelp({super.key, required this.readings, required this.on, required super.child});

  final Map<String, String> readings;
  final bool on;

  /// The reading to show for [text]; null when it has none or the help is off (or absent).
  static String? of(BuildContext context, String text) {
    final help = context.dependOnInheritedWidgetOfExactType<ReadingHelp>();
    if (help == null || !help.on || help.readings.isEmpty) return null;
    return help.readings[plain(text)];
  }

  /// As [of], from a handler: does not make [context] rebuild with the help.
  static String? peek(BuildContext context, String text) {
    final help = context.getInheritedWidgetOfExactType<ReadingHelp>();
    if (help == null || !help.on) return null;
    return help.readings[plain(text)];
  }

  /// Whether [text] is typed in Latin letters only (so it is a reading, not the script).
  static bool isLatin(String text) => !_notLatin.hasMatch(text);
  static final RegExp _notLatin = RegExp(r'[^\u0000-\u024F\u1E00-\u1EFF\u2000-\u206F]');

  /// Whether the card around [context] has readings at all (shown or not).
  static bool available(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReadingHelp>()?.readings.isNotEmpty ?? false;

  static bool isOn(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ReadingHelp>()?.on ?? false;

  /// A text as it is shown: no backticks, no outer space (the readings' key).
  static String plain(String text) => text.replaceAll('`', '').trim();

  /// The style of a reading under or beside a text in [base].
  static TextStyle style(BuildContext context, TextStyle base) => base.copyWith(
        fontSize: (base.fontSize ?? 14) * 0.74,
        fontWeight: FontWeight.w400,
        fontStyle: FontStyle.normal,
        height: 1.2,
        letterSpacing: 0.2,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );

  @override
  bool updateShouldNotify(ReadingHelp oldWidget) => on != oldWidget.on || !identical(readings, oldWidget.readings);
}

/// A reading on a line of its own, under its text.
class ReadingLine extends StatelessWidget {
  const ReadingLine(this.reading, {super.key, required this.base, this.textAlign = TextAlign.center});

  final String reading;
  final TextStyle base;
  final TextAlign textAlign;

  static const keyPrefix = 'reading-line';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        reading,
        key: ValueKey<String>('$keyPrefix:$reading'),
        textAlign: textAlign,
        style: ReadingHelp.style(context, base),
      ),
    );
  }
}

/// Switches the reading help on and off: "abc", gold while on. Shows only on a card that has
/// readings ([ReadingHelp.available]).
class ReadingHelpToggle extends StatelessWidget {
  const ReadingHelpToggle({super.key});

  static const toggleKey = 'reading-help-toggle';

  @override
  Widget build(BuildContext context) {
    if (!ReadingHelp.available(context)) return const SizedBox.shrink();
    final on = ReadingHelp.isOn(context);
    final scheme = Theme.of(context).colorScheme;
    final color = on ? kQuestionSelectGold : scheme.onSurfaceVariant.withValues(alpha: 0.7);
    return Semantics(
      button: true,
      toggled: on,
      label: AppLocalizations.of(context)!.readingHelpToggle,
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey<String>(toggleKey),
        borderRadius: BorderRadius.circular(20),
        onTap: () => ReadingHelpController.instance.set(!on),
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? kQuestionSelectGold.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: on ? 0.55 : 0.4)),
          ),
          child: Text(
            'abc',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  decoration: on ? null : TextDecoration.lineThrough,
                  decorationColor: color,
                ),
          ),
        ),
      ),
    );
  }
}
