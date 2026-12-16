import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/common_widgets/hub_app_bar_title.dart';
import 'package:archipelago/src/common_widgets/study_mode_switch.dart';
import 'package:archipelago/src/features/shared/providers/study_mode_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The centre of the home top bar (narrow shell), between the logo and the bell: on Cards and
/// Learn the "Vocabulary | Theory" switch when the language pair has a course; otherwise (no
/// course yet, and always on Profile) the screen's title; nothing while the pair's mode loads.
class AppHomeBarTitle extends StatelessWidget {
  const AppHomeBarTitle({super.key, required this.tabIndex});

  final int tabIndex;

  static const switchKey = 'home-bar-mode-switch';
  static const titleKey = 'home-bar-title';

  /// Whether the switch shows on [tabIndex] with [studyMode].
  static bool showsSwitch(int tabIndex, StudyModeProvider? studyMode) =>
      tabIndex != AppHomeTabIndex.profile && (studyMode?.ready ?? false) && studyMode!.hasCourse;

  @override
  Widget build(BuildContext context) {
    final studyMode = Provider.of<StudyModeProvider?>(context);
    // The pair's mode and course are not known yet: neither, so no title flashes before the switch.
    if (tabIndex != AppHomeTabIndex.profile && studyMode != null && !studyMode.ready) {
      return const SizedBox.shrink();
    }
    if (studyMode != null && showsSwitch(tabIndex, studyMode)) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: StudyModeSwitch(
          key: const ValueKey<String>(switchKey),
          mode: studyMode.mode,
          onChanged: studyMode.select,
        ),
      );
    }
    final l10n = AppLocalizations.of(context)!;
    return KeyedSubtree(
      key: const ValueKey<String>(titleKey),
      child: switch (tabIndex) {
        AppHomeTabIndex.cards => HubAppBarTitle(title: l10n.navCards, brand: l10n.hubCardsBrand),
        AppHomeTabIndex.learn => HubAppBarTitle(title: l10n.navLearn, brand: l10n.hubCardsBrand),
        _ => Text(
            l10n.navProfile,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: Colors.white),
          ),
      },
    );
  }
}
