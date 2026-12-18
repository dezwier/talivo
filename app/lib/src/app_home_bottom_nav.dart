import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:archipelago/src/app_home_glass_tab_bar.dart';
import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/common_widgets/app_snackbar_toast.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Bottom bar for [TalivoAppHome]: first, on the left, the learning language (its flag; a tap
/// opens the language picker, [onLanguageTap], not a tab), then the tabs Cards / Learn / Profile.
/// On iPhone it is Apple's own tab bar ([AppHomeGlassTabBar]); elsewhere a Material bar.
class AppHomeBottomNav extends StatelessWidget {
  const AppHomeBottomNav({
    super.key,
    required this.currentIndex,
    required this.navPulseTicks,
    required this.onTap,
    required this.l10n,
    required this.languageCode,
    required this.languageLabel,
    this.languageTooltip,
    required this.onLanguageTap,
    this.androidBottomInsetExtra = 4,
    this.navPulseDuration = const Duration(milliseconds: 920),
    this.itemKeys,
    this.languageFlagAnchor,
  });

  /// The language item's key in [itemKeys], after the tabs' ([AppHomeTabIndex]); in the bar it
  /// comes first.
  static const languageItem = AppHomeTabIndex.count;

  /// Where a tab ([AppHomeTabIndex]) sits in the bar: after the language.
  static int barIndexOfTab(int tab) => tab + 1;

  /// The tabs and the language item.
  static const itemCount = AppHomeTabIndex.count + 1;

  static const languageFlagKey = 'home-nav-language-flag';

  /// The selected tab ([AppHomeTabIndex]).
  final int currentIndex;

  /// Pulses the selected tab's icon (not on iPhone, where Apple's bar animates it).
  final List<int> navPulseTicks;

  /// A tab was tapped ([AppHomeTabIndex]).
  final ValueChanged<int> onTap;

  /// The learning language shown by the language item; null shows a globe.
  final String? languageCode;
  final String languageLabel;

  /// The full language name (the label drops the variant); defaults to "learning language".
  final String? languageTooltip;

  /// The language item was tapped (the picker grows out of [languageFlagAnchor]).
  final VoidCallback onLanguageTap;

  /// On the language item's flag, so the picker can open from where it is.
  final GlobalKey? languageFlagAnchor;
  final AppLocalizations l10n;
  final double androidBottomInsetExtra;
  final Duration navPulseDuration;

  /// One key per item ([itemCount]: the tabs, then the language, [languageItem]), on an
  /// invisible box over that item, so the app tour can highlight it (the bar items themselves
  /// take no keys).
  final List<GlobalKey>? itemKeys;

  Widget _pulseIcon(int index, IconData iconData) {
    final tick = navPulseTicks[index];
    if (tick == 0) return Icon(iconData);
    return TweenAnimationBuilder<double>(
      key: ValueKey('nav-pulse-$index-$tick'),
      tween: Tween<double>(begin: 0, end: 1),
      duration: navPulseDuration,
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        final scale = t < 0.45
            ? lerpDouble(1.0, 1.18, t / 0.45)!
            : lerpDouble(1.3, 1.0, (t - 0.45) / 0.55)!;
        return Transform.scale(scale: scale, child: child);
      },
      child: Icon(iconData),
    );
  }

  List<BottomNavigationBarItem> _navItems(AppLocalizations l10n) {
    return [
      BottomNavigationBarItem(
        icon: _languageIcon(),
        label: languageLabel,
        tooltip: languageTooltip ?? l10n.settingsLanguageLabelLearning,
      ),
      BottomNavigationBarItem(
        icon: const Icon(Icons.view_carousel_outlined),
        activeIcon: _pulseIcon(AppHomeTabIndex.cards, Icons.view_carousel),
        label: l10n.navCards,
      ),
      BottomNavigationBarItem(
        icon: const Icon(Icons.school_outlined),
        activeIcon: _pulseIcon(AppHomeTabIndex.learn, Icons.school),
        label: l10n.navLearn,
      ),
      BottomNavigationBarItem(
        icon: const Icon(Icons.person_outline),
        activeIcon: _pulseIcon(AppHomeTabIndex.profile, Icons.person),
        label: l10n.navProfile,
      ),
    ];
  }

  Widget _languageIcon() {
    final code = languageCode;
    return KeyedSubtree(
      key: languageFlagAnchor,
      child: SizedBox(
        key: const ValueKey<String>(languageFlagKey),
        height: 24,
        child: Center(
          child: code == null || code.isEmpty
              ? const Icon(Icons.language)
              // As wide as the tab icons' glyphs.
              : LanguageFlagWidget(languageCode: code, size: 28),
        ),
      ),
    );
  }

  void _onItemTap(BuildContext context, int index) {
    if (index == 0) {
      onLanguageTap();
      return;
    }
    onTap(index - 1);
  }

  @override
  Widget build(BuildContext context) {
    final isIos = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    if (isIos) {
      // Toasts float above the bar instead of covering it.
      return AppSnackbarBottomObstruction(
        child: _withItemAnchors(
          AppHomeGlassTabBar(
            currentIndex: currentIndex,
            onTap: onTap,
            languageCode: languageCode,
            languageLabel: languageLabel,
            languageTooltip: languageTooltip,
            onLanguageTap: onLanguageTap,
            l10n: l10n,
          ),
          flagAnchor: languageFlagAnchor,
        ),
      );
    }
    final mediaQuery = MediaQuery.of(context);
    final theme = Theme.of(context);
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final navBackgroundColor = theme.bottomNavigationBarTheme.backgroundColor ??
        theme.colorScheme.surface;
    final systemBottomInset = mediaQuery.viewPadding.bottom;
    final nav = BottomNavigationBar(
      currentIndex: barIndexOfTab(currentIndex),
      type: BottomNavigationBarType.fixed,
      backgroundColor: navBackgroundColor,
      elevation: 0,
      selectedItemColor: theme.colorScheme.onSurface,
      unselectedItemColor: theme.colorScheme.onSurface.withValues(alpha: 0.75),
      onTap: (index) => _onItemTap(context, index),
      items: _navItems(l10n),
    );

    final bottomInset =
        isAndroid ? systemBottomInset + androidBottomInsetExtra : 0.0;
    // Toasts float above the bar instead of covering it.
    return AppSnackbarBottomObstruction(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: navBackgroundColor,
          border: Border(
            top: BorderSide(
              color: theme.dividerColor.withValues(alpha: 0.35),
              width: 0.5,
            ),
          ),
        ),
        child: Theme(
          data: theme.copyWith(
            canvasColor: navBackgroundColor,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: MediaQuery(
            data: mediaQuery.copyWith(
              padding: mediaQuery.padding.copyWith(bottom: 0),
              viewPadding: mediaQuery.viewPadding.copyWith(bottom: 0),
            ),
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: _withItemAnchors(nav),
            ),
          ),
        ),
      ),
    );
  }

  /// Both bars give every item an equal share of the width. [flagAnchor] goes over the flag
  /// where the bar has no Flutter widget for it (Apple's bar draws its own items).
  Widget _withItemAnchors(Widget nav, {GlobalKey? flagAnchor}) {
    final keys = itemKeys;
    if ((keys == null || keys.isEmpty) && flagAnchor == null) return nav;
    Widget item(int i) {
      final box =
          SizedBox.expand(key: keys == null || keys.isEmpty ? null : keys[i]);
      return i == languageItem && flagAnchor != null
          ? KeyedSubtree(key: flagAnchor, child: box)
          : box;
    }

    return Stack(
      children: [
        nav,
        Positioned.fill(
          child: IgnorePointer(
            child: Row(
              children: [
                for (final i in [
                  languageItem,
                  for (var t = 0; t < languageItem; t++) t
                ])
                  Expanded(child: item(i)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
