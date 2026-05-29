import 'dart:ui' show lerpDouble;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Bottom tab bar for [TalivoAppHome] (Create / Cards / Learn / Profile).
class AppHomeBottomNav extends StatelessWidget {
  const AppHomeBottomNav({
    super.key,
    required this.currentIndex,
    required this.navPulseTicks,
    required this.onTap,
    required this.l10n,
    this.iosBottomInsetCap = 24,
    this.androidBottomInsetExtra = 4,
    this.iosNavTopWhitespace = 8,
    this.navPulseDuration = const Duration(milliseconds: 920),
  });

  final int currentIndex;
  final List<int> navPulseTicks;
  final ValueChanged<int> onTap;
  final AppLocalizations l10n;
  final double iosBottomInsetCap;
  final double androidBottomInsetExtra;
  final double iosNavTopWhitespace;
  final Duration navPulseDuration;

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

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final theme = Theme.of(context);
    final isIos = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final navBackgroundColor = theme.bottomNavigationBarTheme.backgroundColor ??
        theme.colorScheme.surface;
    final isIPhoneWithBottomInset = isIos && mediaQuery.padding.bottom > 0;
    final systemBottomInset = mediaQuery.viewPadding.bottom;
    final nav = isIos
        ? CupertinoTabBar(
            currentIndex: currentIndex,
            border: const Border(),
            backgroundColor: navBackgroundColor,
            activeColor: theme.colorScheme.onSurface,
            inactiveColor: theme.colorScheme.onSurface.withValues(alpha: 0.75),
            onTap: onTap,
            items: [
              BottomNavigationBarItem(
                icon: const Icon(Icons.edit_outlined),
                activeIcon: _pulseIcon(0, Icons.edit),
                label: l10n.navCreate,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.view_carousel_outlined),
                activeIcon: _pulseIcon(1, Icons.view_carousel),
                label: l10n.navCards,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.school_outlined),
                activeIcon: _pulseIcon(2, Icons.school),
                label: l10n.navLearn,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.person_outline),
                activeIcon: _pulseIcon(3, Icons.person),
                label: l10n.navProfile,
              ),
            ],
          )
        : BottomNavigationBar(
            currentIndex: currentIndex,
            type: BottomNavigationBarType.fixed,
            backgroundColor: navBackgroundColor,
            elevation: 0,
            selectedItemColor: theme.colorScheme.onSurface,
            unselectedItemColor:
                theme.colorScheme.onSurface.withValues(alpha: 0.75),
            onTap: onTap,
            items: [
              BottomNavigationBarItem(
                icon: const Icon(Icons.edit_outlined),
                activeIcon: _pulseIcon(0, Icons.edit),
                label: l10n.navCreate,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.view_carousel_outlined),
                activeIcon: _pulseIcon(1, Icons.view_carousel),
                label: l10n.navCards,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.school_outlined),
                activeIcon: _pulseIcon(2, Icons.school),
                label: l10n.navLearn,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.person_outline),
                activeIcon: _pulseIcon(3, Icons.person),
                label: l10n.navProfile,
              ),
            ],
          );

    final bottomInset = isIPhoneWithBottomInset
        ? iosBottomInsetCap
        : isAndroid
            ? systemBottomInset + androidBottomInsetExtra
            : 0.0;
    return DecoratedBox(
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
            child: nav,
          ),
        ),
      ),
    );
  }
}
