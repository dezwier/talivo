import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/app_logo.dart';
import 'package:archipelago/src/app_home_tab_index.dart';

// Fixed color for top bars - same in light and dark theme
const Color _topBarTextColor = Colors.white;

class TopAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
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
    this.currentIndex,
    this.onNavigationChanged,
    this.showNavigation = false,
    this.onLogoPressed,
    this.actions,
    this.omitTitle = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Glossy gradient: highlight top-left, base mid, darker bottom-right
    // Subtle cool tint so one side reads as very dark green-grey.
    const glossLight = Color(0xFF626A62);
    const baseLight = Color.fromARGB(255, 74, 74, 74);
    const glossDark = Color.fromARGB(255, 42, 46, 42);
    const baseDark = Color(0xFF757575);
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0.0, 0.6, 1.0],
      colors: isDark
          ? [glossDark, baseDark, const Color(0xFF5C5C5C)]
          : [glossLight, baseLight, const Color(0xFF353535)],
    );
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 2,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: AppBar(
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
                        assetPath:
                            'assets/images/app_logo_mark_transparant.png',
                        width: 40,
                        height: 32,
                      ),
                    ),
                  ),
                ),
              )
            : null,
        title: showNavigation
            ? Builder(
                builder: (context) {
                  final l10n = AppLocalizations.of(context)!;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildNavButton(
                        context,
                        icon: Icons.edit_outlined,
                        selectedIcon: Icons.edit,
                        label: l10n.navCreate,
                        index: AppHomeTabIndex.create,
                      ),
                      const SizedBox(width: 8),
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
                        icon: Icons.menu_book_outlined,
                        selectedIcon: Icons.menu_book,
                        label: l10n.navGuide,
                        index: AppHomeTabIndex.guide,
                      ),
                      const SizedBox(width: 8),
                      _buildNavButton(
                        context,
                        icon: Icons.forum_outlined,
                        selectedIcon: Icons.forum,
                        label: l10n.navChat,
                        index: AppHomeTabIndex.chat,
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
                : Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: AppTypography.scaleFontSize(24),
                    ),
                  ),
        centerTitle: true,
        actions: actions ?? const [],
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: _topBarTextColor,
      ),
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
    return InkWell(
      onTap: onNavigationChanged != null
          ? () => onNavigationChanged!(index)
          : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.white.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? selectedIcon : icon,
              size: 20,
              color: _topBarTextColor,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: _topBarTextColor,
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
