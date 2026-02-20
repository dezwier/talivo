import 'package:flutter/material.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/app_logo.dart';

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

  const TopAppBar({
    super.key,
    this.title = 'Talivo',
    this.currentIndex,
    this.onNavigationChanged,
    this.showNavigation = false,
    this.onLogoPressed,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Glossy gradient: highlight top-left, base mid, darker bottom-right
    const glossLight = Color(0xFF656565);
    const baseLight = Color.fromARGB(255, 74, 74, 74);
    const glossDark = Color.fromARGB(255, 44, 44, 44);
    const baseDark = Color(0xFF757575);
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0.0, 0.6, 1.0],
      colors: isDark
          ? [glossDark, baseDark, Color(0xFF5C5C5C)]
          : [glossLight, baseLight, Color(0xFF353535)],
    );
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 2,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: AppBar(
        leading: onLogoPressed != null
            ? Padding(
                padding: const EdgeInsets.only(left: 8.0),
                child: Center(
                  child: InkWell(
                    onTap: onLogoPressed,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(4.0),
                      child: const AppLogo(
                        assetPath: 'assets/images/app_logo_transparant.png',
                        width: 40,
                        height: 32,
                      ),
                    ),
                  ),
                ),
              )
            : null,
        title: showNavigation
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildNavButton(
                    context,
                    icon: Icons.edit_outlined,
                    selectedIcon: Icons.edit,
                    label: 'Create',
                    index: 0,
                  ),
                  const SizedBox(width: 8),
                  _buildNavButton(
                    context,
                    icon: Icons.menu_book_outlined,
                    selectedIcon: Icons.menu_book,
                    label: 'Dictionary',
                    index: 1,
                  ),
                  const SizedBox(width: 8),
                  _buildNavButton(
                    context,
                    icon: Icons.school_outlined,
                    selectedIcon: Icons.school,
                    label: 'Learn',
                    index: 2,
                  ),
                  const SizedBox(width: 8),
                  _buildNavButton(
                    context,
                    icon: Icons.folder_special_outlined,
                    selectedIcon: Icons.folder_special,
                    label: 'Topic Islands',
                    index: 3,
                  ),
                  const SizedBox(width: 8),
                  _buildNavButton(
                    context,
                    icon: Icons.person_outline,
                    selectedIcon: Icons.person,
                    label: 'Profile',
                    index: 4,
                  ),
                ],
              )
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
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.white.withOpacity(0.2)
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
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

