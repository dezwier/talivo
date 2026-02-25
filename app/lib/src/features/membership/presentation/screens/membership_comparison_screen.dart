import 'package:flutter/material.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';

/// Full-screen membership comparison (drawer-style header + content).
/// Opened from Profile when user taps "Join".
class MembershipComparisonScreen extends StatelessWidget {
  const MembershipComparisonScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final topBarColor = Theme.of(context).colorScheme.primary;
    const topBarTextColor = Colors.white;
    final l10n = AppLocalizations.of(context)!;

    final padding = MediaQuery.of(context).padding;
    return Scaffold(
      body: Column(
        children: [
          // Header - same style and height as InfoDrawer (padding.top + content)
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(
              top: padding.top,
              left: 16.0,
              right: 8.0,
              bottom: 12.0,
            ),
            decoration: BoxDecoration(
              color: topBarColor,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 2,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    l10n.membershipTitle,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: AppTypography.scaleFontSize(22),
                      color: topBarTextColor,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: topBarTextColor),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  ),
                ],
              ),
            ),
          Expanded(
            child: const MembershipComparisonContent(),
          ),
        ],
      ),
    );
  }
}
