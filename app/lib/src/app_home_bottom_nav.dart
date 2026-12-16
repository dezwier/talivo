import 'dart:ui' show lerpDouble;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/common_widgets/app_snackbar_toast.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Bottom bar for [TalivoAppHome]: the tabs Cards / Learn / Profile and, last, the learning
/// language (its flag; a tap opens the language picker, [onLanguageTap], not a tab).
class AppHomeBottomNav extends StatelessWidget {
  const AppHomeBottomNav({
    super.key,
    required this.currentIndex,
    required this.navPulseTicks,
    required this.onTap,
    required this.l10n,
    required this.languageCode,
    required this.languageLabel,
    required this.onLanguageTap,
    this.iosBottomInsetCap = 24,
    this.androidBottomInsetExtra = 4,
    this.iosNavTopWhitespace = 8,
    this.navPulseDuration = const Duration(milliseconds: 920),
    this.itemKeys,
  });

  /// The item of the learning language, after the tabs.
  static const languageItem = AppHomeTabIndex.count;

  /// The tabs and the language item.
  static const itemCount = AppHomeTabIndex.count + 1;

  static const languageFlagKey = 'home-nav-language-flag';

  /// The selected tab ([AppHomeTabIndex]).
  final int currentIndex;
  final List<int> navPulseTicks;

  /// A tab was tapped ([AppHomeTabIndex]).
  final ValueChanged<int> onTap;

  /// The learning language shown by the language item; null shows a globe.
  final String? languageCode;
  final String languageLabel;

  /// The language item was tapped; [Rect] is the item in global coordinates (the picker opens there).
  final ValueChanged<Rect> onLanguageTap;
  final AppLocalizations l10n;
  final double iosBottomInsetCap;
  final double androidBottomInsetExtra;
  final double iosNavTopWhitespace;
  final Duration navPulseDuration;

  /// One key per item ([itemCount]), on an invisible box over that item, so
  /// the app tour can highlight it (the bar items themselves take no keys).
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
      BottomNavigationBarItem(
        icon: _languageIcon(),
        label: languageLabel,
        tooltip: l10n.settingsLanguageLabelLearning,
      ),
    ];
  }

  Widget _languageIcon() {
    final code = languageCode;
    return SizedBox(
      key: const ValueKey<String>(languageFlagKey),
      height: 24,
      child: Center(
        child: code == null || code.isEmpty
            ? const Icon(Icons.language)
            : LanguageFlagWidget(languageCode: code, size: 22),
      ),
    );
  }

  void _onItemTap(BuildContext context, int index) {
    if (index != languageItem) {
      onTap(index);
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final width = box.size.width / itemCount;
    final origin = box.localToGlobal(Offset(width * languageItem, 0));
    onLanguageTap(origin & Size(width, box.size.height));
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final theme = Theme.of(context);
    final isIos = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final navBackgroundColor = theme.bottomNavigationBarTheme.backgroundColor ??
        theme.colorScheme.surface;
    final systemBottomInset = mediaQuery.viewPadding.bottom;
    final nav = isIos
        ? CupertinoTabBar(
            currentIndex: currentIndex,
            border: const Border(),
            backgroundColor: navBackgroundColor,
            activeColor: theme.colorScheme.onSurface,
            inactiveColor: theme.colorScheme.onSurface.withValues(alpha: 0.75),
            onTap: (index) => _onItemTap(context, index),
            items: _navItems(l10n),
          )
        : BottomNavigationBar(
            currentIndex: currentIndex,
            type: BottomNavigationBarType.fixed,
            backgroundColor: navBackgroundColor,
            elevation: 0,
            selectedItemColor: theme.colorScheme.onSurface,
            unselectedItemColor:
                theme.colorScheme.onSurface.withValues(alpha: 0.75),
            onTap: (index) => _onItemTap(context, index),
            items: _navItems(l10n),
          );

    final bottomInset = isIos && systemBottomInset > 0
        ? iosBottomInsetCap
        : isAndroid
            ? systemBottomInset + androidBottomInsetExtra
            : 0.0;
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
              padding: EdgeInsets.only(
                top: isIos ? iosNavTopWhitespace : 0,
                bottom: bottomInset,
              ),
              child: _withItemAnchors(nav),
            ),
          ),
        ),
      ),
    );
  }

  /// Both bar styles give every item an equal share of the width.
  Widget _withItemAnchors(Widget nav) {
    final keys = itemKeys;
    if (keys == null || keys.isEmpty) return nav;
    return Stack(
      children: [
        nav,
        Positioned.fill(
          child: IgnorePointer(
            child: Row(
              children: [
                for (final key in keys)
                  Expanded(child: SizedBox.expand(key: key)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
