import 'dart:ui' show lerpDouble;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart' show LfdAvatar;
import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;
import 'package:archipelago/src/app_home_glass_tab_bar.dart';
import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/common_widgets/app_snackbar_toast.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Bottom bar for [TalivoAppHome]: first, on the left, the learning language (its flag; a tap
/// opens the language picker, [onLanguageTap], not a tab), then the tabs Cards / Learn / Profile.
/// On iPhone with iOS 26 it is Apple's glass tab bar ([AppHomeGlassTabBar]); below it a
/// Cupertino bar, elsewhere a Material bar.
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
    this.iosBottomInsetCap = 24,
    this.androidBottomInsetExtra = 4,
    this.iosNavTopWhitespace = 8,
    this.navPulseDuration = const Duration(milliseconds: 920),
    this.itemKeys,
    this.languageFlagAnchor,
    this.avatarId,
    this.avatarSeed,
  });

  /// The language item's key in [itemKeys], after the tabs' ([AppHomeTabIndex]); in the bar it
  /// comes first.
  static const languageItem = AppHomeTabIndex.count;

  /// Where a tab ([AppHomeTabIndex]) sits in the bar: after the language.
  static int barIndexOfTab(int tab) => tab + 1;

  /// The tabs and the language item.
  static const itemCount = AppHomeTabIndex.count + 1;

  static const languageFlagKey = 'home-nav-language-flag';

  /// On the ring round the avatar while Profile is the tab open.
  static const profileRingKey = 'home-nav-profile-ring';

  /// The fade of the page colour behind the glass bar (iOS 26).
  static const glassFadeKey = 'home-nav-glass-fade';

  /// How far the fade reaches above the bar: up to the floating buttons, which sit 12 above it.
  static const _glassFadeOverhang = 12.0;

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

  /// The signed-in user's avatar (lfd_account) on Profile; null [avatarSeed]: signed out, the
  /// person icon.
  final String? avatarId;
  final Object? avatarSeed;
  final AppLocalizations l10n;
  final double iosBottomInsetCap;
  final double androidBottomInsetExtra;
  final double iosNavTopWhitespace;
  final Duration navPulseDuration;

  /// One key per item ([itemCount]: the tabs, then the language, [languageItem]), on an
  /// invisible box over that item, so the app tour can highlight it (the bar items themselves
  /// take no keys).
  final List<GlobalKey>? itemKeys;

  Widget _pulseIcon(int index, IconData iconData) =>
      _pulse(index, Icon(iconData));

  Widget _pulse(int index, Widget icon) {
    final tick = navPulseTicks[index];
    if (tick == 0) return icon;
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
      child: icon,
    );
  }

  /// The user's avatar, as wide as the other icons; ringed when Profile is open.
  Widget _avatarIcon(Object seed, {required bool open, required Color ring}) {
    final avatar = LfdAvatar(id: avatarId, seed: seed, size: 26);
    if (!open) return avatar;
    return Container(
      key: const ValueKey<String>(profileRingKey),
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ring, width: 1.5),
      ),
      child: LfdAvatar(id: avatarId, seed: seed, size: 22),
    );
  }

  List<BottomNavigationBarItem> _navItems(AppLocalizations l10n, Color ring) {
    final seed = avatarSeed;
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
        icon: seed == null
            ? const Icon(Icons.person_outline)
            : _avatarIcon(seed, open: false, ring: ring),
        activeIcon: _pulse(
          AppHomeTabIndex.profile,
          seed == null
              ? const Icon(Icons.person)
              : _avatarIcon(seed, open: true, ring: ring),
        ),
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

  /// The glass bar floats over the content. Apple's apps fade a scroll view's content out under
  /// it; Flutter's pages are not UIKit scroll views, so this does it: the page colour, from
  /// clear a little above the bar to 60% at the bottom, so the labels read over any card while
  /// the glass still shows the colour beneath.
  static Widget _withGlassFade(BuildContext context, Widget bar) {
    final page = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: -_glassFadeOverhang,
          bottom: 0,
          child: IgnorePointer(
            key: const ValueKey<String>(glassFadeKey),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.45, 1],
                  colors: [
                    page.withValues(alpha: 0),
                    page.withValues(alpha: 0.35),
                    page.withValues(alpha: 0.6),
                  ],
                ),
              ),
            ),
          ),
        ),
        bar,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (AppHomeGlassTabBar.isUsed) {
      // Toasts float above the bar instead of covering it. The tabs run under it, so a card
      // lifted while it turns would cover it: the bar rides above turning cards, as the
      // floating buttons do.
      return AboveTurningCards(
        child: AppSnackbarBottomObstruction(
          child: _withGlassFade(context, AppHomeGlassTabBar(
            currentIndex: currentIndex,
            onTap: onTap,
            languageCode: languageCode,
            languageLabel: languageLabel,
            languageTooltip: languageTooltip,
            onLanguageTap: onLanguageTap,
            l10n: l10n,
            itemKeys: itemKeys,
            flagAnchor: languageFlagAnchor,
            avatarId: avatarId,
            avatarSeed: avatarSeed,
          )),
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
    final isIos = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final nav = isIos
        ? CupertinoTabBar(
            currentIndex: barIndexOfTab(currentIndex),
            border: const Border(),
            backgroundColor: navBackgroundColor,
            activeColor: theme.colorScheme.onSurface,
            inactiveColor: theme.colorScheme.onSurface.withValues(alpha: 0.75),
            onTap: (index) => _onItemTap(context, index),
            items: _navItems(l10n, theme.colorScheme.onSurface),
          )
        : BottomNavigationBar(
            currentIndex: barIndexOfTab(currentIndex),
            type: BottomNavigationBarType.fixed,
            backgroundColor: navBackgroundColor,
            elevation: 0,
            selectedItemColor: theme.colorScheme.onSurface,
            unselectedItemColor:
                theme.colorScheme.onSurface.withValues(alpha: 0.75),
            onTap: (index) => _onItemTap(context, index),
            items: _navItems(l10n, theme.colorScheme.onSurface),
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

  /// The bar gives every item an equal share of the width.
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
                for (final key in [
                  keys[languageItem],
                  ...keys.take(languageItem),
                ])
                  Expanded(child: SizedBox.expand(key: key)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
