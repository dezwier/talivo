import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/app_home_bottom_nav.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The home bar on iPhone: Apple's own tab bar (Liquid Glass on iOS 26; below it the package's
/// Cupertino bar). First the learning language's flag, an action that opens the picker and is
/// never selected, then the tabs Cards, Learn, Profile.
class AppHomeGlassTabBar extends StatelessWidget {
  const AppHomeGlassTabBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.languageCode,
    required this.languageLabel,
    this.languageTooltip,
    required this.onLanguageTap,
    required this.l10n,
  });

  /// Whether the home bar is this one: on iPhone. It floats, so the home's content runs under it.
  static bool get isUsed =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// The tab icons' size: on the glass bar none (0), so UIKit sizes them as in native apps;
  /// the Cupertino bar the package draws below iOS 26 needs a real one.
  static double symbolSize({required bool nativeGlass}) => nativeGlass ? 0 : 24;

  /// The selected tab ([AppHomeTabIndex]).
  final int currentIndex;

  /// A tab was tapped ([AppHomeTabIndex]).
  final ValueChanged<int> onTap;
  final String? languageCode;
  final String languageLabel;
  final String? languageTooltip;
  final VoidCallback onLanguageTap;
  final AppLocalizations l10n;

  CNTabBarItem _languageItem() {
    final asset = languageFlagAsset(languageCode);
    return CNTabBarItem(
      label: languageLabel,
      semanticLabel: languageTooltip ?? l10n.settingsLanguageLabelLearning,
      imageAsset: asset == null ? null : CNImageAsset(asset),
      icon: asset == null
          ? CNSymbol('globe',
              size:
                  symbolSize(nativeGlass: PlatformVersion.shouldUseNativeGlass))
          : null,
      onPressed: onLanguageTap,
    );
  }

  static CNTabBarItem _tab(String label, String symbol) {
    final size = symbolSize(nativeGlass: PlatformVersion.shouldUseNativeGlass);
    return CNTabBarItem(
      label: label,
      icon: CNSymbol(symbol, size: size),
      activeIcon: CNSymbol('$symbol.fill', size: size),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CNTabBar(
      currentIndex: AppHomeBottomNav.barIndexOfTab(currentIndex),
      onTap: (index) => onTap(index - 1),
      tint: Theme.of(context).colorScheme.onSurface,
      items: [
        _languageItem(),
        _tab(l10n.navCards, 'rectangle.stack'),
        _tab(l10n.navLearn, 'graduationcap'),
        _tab(l10n.navProfile, 'person'),
      ],
    );
  }
}
