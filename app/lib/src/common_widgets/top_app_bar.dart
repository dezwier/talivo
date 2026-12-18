import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/app_logo.dart';
import 'package:archipelago/src/common_widgets/apple_glass.dart';
import 'package:archipelago/src/app_home_tab_index.dart';

/// The home's top bar: the logo, the title (or the wide shell's tabs) and the actions, on the
/// page's own colour in either theme, ink in the theme's.
class TopAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final Widget? titleWidget;
  final int? currentIndex;
  final ValueChanged<int>? onNavigationChanged;
  final bool showNavigation;
  final VoidCallback? onLogoPressed;

  /// Optional actions shown at the end of the app bar (e.g. info icon for Learn screen).
  final List<Widget>? actions;

  /// When [showNavigation] is false, hides the centered title (e.g. home shell narrow layout).
  final bool omitTitle;

  const TopAppBar({
    super.key,
    this.title = 'Talivo',
    this.titleWidget,
    this.currentIndex,
    this.onNavigationChanged,
    this.showNavigation = false,
    this.onLogoPressed,
    this.actions,
    this.omitTitle = false,
  });

  /// The bar's colour as content scrolls under it (Android and iOS below 26): the page's own
  /// colour at rest, a tone of the surface once something passes under. On Apple's glass the
  /// bar stays the page's colour and the content fades out beneath it instead.
  static Color background(BuildContext context, Set<WidgetState> states) {
    final theme = Theme.of(context);
    return states.contains(WidgetState.scrolledUnder) && !AppleGlass.isUsed
        ? theme.colorScheme.surfaceContainer
        : theme.scaffoldBackgroundColor;
  }

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return AppBar(
      toolbarHeight: 42,
      leadingWidth: onLogoPressed != null ? 56 : null,
      leading: onLogoPressed != null
          ? Padding(
              padding: const EdgeInsets.only(left: 8.0),
              child: Center(
                child: InkWell(
                  onTap: onLogoPressed,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                    child: AppLogo(
                      assetPath: 'assets/images/app_logo_mark_transparant.png',
                      width: 40,
                      height: 32,
                    ),
                  ),
                ),
              ),
            )
          : null,
      titleSpacing: titleWidget != null ? 8 : null,
      title: showNavigation
          ? Builder(
              builder: (context) {
                final l10n = AppLocalizations.of(context)!;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildNavButton(
                      context,
                      icon: Icons.view_carousel_outlined,
                      selectedIcon: Icons.view_carousel,
                      label: l10n.navCards,
                      index: AppHomeTabIndex.cards,
                    ),
                    const SizedBox(width: 8),
                    _buildNavButton(
                      context,
                      icon: Icons.school_outlined,
                      selectedIcon: Icons.school,
                      label: l10n.navLearn,
                      index: AppHomeTabIndex.learn,
                    ),
                    const SizedBox(width: 8),
                    _buildNavButton(
                      context,
                      icon: Icons.person_outline,
                      selectedIcon: Icons.person,
                      label: l10n.navProfile,
                      index: AppHomeTabIndex.profile,
                    ),
                  ],
                );
              },
            )
          : omitTitle
              ? const SizedBox.shrink()
              : (titleWidget ??
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: AppTypography.scaleFontSize(24),
                    ),
                  )),
      centerTitle: true,
      actions: actions ?? const [],
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      backgroundColor: WidgetStateColor.resolveWith((states) => background(context, states)),
      foregroundColor: ink,
    );
  }

  Widget _buildNavButton(
    BuildContext context, {
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    required int index,
  }) {
    final isSelected = currentIndex == index;
    final ink = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: onNavigationChanged != null ? () => onNavigationChanged!(index) : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
        decoration: BoxDecoration(
          color: isSelected ? ink.withValues(alpha: 0.08) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? selectedIcon : icon,
              size: 20,
              color: ink,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: ink,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                fontSize: AppTypography.scaleFontSize(14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(48);
}
